"""Random city offers, transactional shopping and permanent fleet casualties."""
import concurrent.futures
from copy import deepcopy
import json
from pathlib import Path
import sys
import tempfile
import time
import unittest

sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'server'))
from service import Store, ServiceError, ITEMS, FLEET_CAP


class CityFleetTests(unittest.TestCase):
    def setUp(self):
        self.tmp=tempfile.TemporaryDirectory();self.store=Store(Path(self.tmp.name)/'cities.sqlite3','test-only-key')
        self.a=self.store.register('City_A','city-test-password')['profile']['user_id']
        self.b=self.store.register('City_B','city-test-password')['profile']['user_id']
        with self.store.transaction() as db:
            p=self.store._profile(self.store._user(db,self.a));p['salvage']=10000;self.store._save(db,self.a,p)
    def tearDown(self): self.tmp.cleanup()
    def visit(self,uid=None,planet=0):return self.store.city_visit(uid or self.a,planet)['board']
    def buy(self,board,offer,request='city-request-00000001',uid=None):return self.store.city_buy(uid or self.a,board['visit_id'],offer['id'],request)
    def duel(self,mid='city-duel'):
        return self.store.start_match(mid,[dict(user_id=self.a,team=0),dict(user_id=self.b,team=1)],mode='fleet_duel')

    def test_visits_have_unique_arrivals_and_safe_vendor_stock(self):
        previous=None
        for planet in range(3):
            board=self.visit(planet=planet)
            self.assertEqual(len(board['people']),18);self.assertEqual(len(board['offers']),20)
            self.assertEqual(len({p['spot'] for p in board['people']}),18)
            self.assertEqual(len([o for o in board['offers'] if o['kind']=='recruit']),8)
            for offer in board['offers']:
                self.assertGreater(offer['cost'],0)
                if offer['kind']=='part':self.assertNotIn(ITEMS[offer['item']]['rarity'],['legendary','mythic'])
                else:
                    self.assertTrue(offer['vessel']['permadeath'])
                    self.assertIn(offer['vessel']['trait']['id'],['gunner','navigator','engineer','veteran','pathfinder'])
                    self.assertTrue(all(item in ITEMS for item in offer['grants']))
            if previous:self.assertNotEqual(previous['visit_id'],board['visit_id']);self.assertNotEqual(previous['people'],board['people'])
            previous=board
        for invalid in [-1,3,True,'0',None]:
            with self.assertRaises(ServiceError):self.visit(planet=invalid)

    def test_enlistment_persists_the_exact_person_trait_ship_and_fittings(self):
        board=self.visit();offer=board['offers'][0];before=self.store.me(self.a)
        reply=self.buy(board,offer)
        ship=reply['profile']['fleet_roster'][-1]
        self.assertEqual(ship['id'],reply['ship_id'])
        for key in ['name','hull','loadout','pilot_name','trait','permadeath']:self.assertEqual(ship[key],offer['vessel'][key])
        self.assertEqual(reply['profile']['salvage'],before['salvage']-offer['cost'])
        self.assertIn(ship['id'],reply['profile']['battle_fleet'])
        self.assertIn(offer['id'],reply['board']['sold'])
        self.assertEqual(Store(self.store.path,'test-only-key').me(self.a)['fleet_roster'][-1],ship)

    def test_retry_and_simultaneous_buy_only_charge_once(self):
        board=self.visit();offer=board['offers'][0]
        with concurrent.futures.ThreadPoolExecutor(4) as pool:
            result=list(pool.map(lambda _:self.buy(board,offer),range(4)))
        self.assertEqual(len({r['ship_id'] for r in result}),1)
        self.assertEqual(self.store.me(self.a)['salvage'],10000-offer['cost'])
        self.assertEqual(len(self.store.me(self.a)['fleet_roster']),4)
        with self.assertRaises(ServiceError):self.buy(board,board['offers'][1])
        with self.assertRaises(ServiceError):self.buy(board,offer,'city-request-00000002')

    def test_different_requests_cannot_take_the_same_contract(self):
        board=self.visit();offer=board['offers'][0]
        def buy(i):
            try:self.buy(board,offer,f'competing-order-{i:016}');return True
            except ServiceError:return False
        with concurrent.futures.ThreadPoolExecutor(4) as pool:self.assertEqual(sum(pool.map(buy,range(4))),1)
        self.assertEqual(len(self.store.me(self.a)['fleet_roster']),4)

    def test_parts_are_exactly_one_copy_at_the_server_price(self):
        board=self.visit();offer=next(o for o in board['offers'] if o['kind']=='part')
        before=self.store.me(self.a);count=before['inventory'].get(offer['item'],{}).get('count',0)
        reply=self.buy(board,offer)
        self.assertEqual(reply['ship_id'],'')
        self.assertEqual(reply['profile']['inventory'][offer['item']]['count'],count+1)
        self.assertEqual(reply['profile']['salvage'],before['salvage']-offer['cost'])

    def test_foreign_stale_expired_and_unknown_offers_cannot_spend_currency(self):
        board=self.visit();offer=board['offers'][0];before=self.store.me(self.a)
        self.visit(uid=self.b)
        with self.assertRaises(ServiceError):self.buy(board,offer,uid=self.b)
        with self.assertRaises(ServiceError):self.store.city_buy(self.a,board['visit_id'],'forged-price', 'city-request-00000002')
        self.visit()
        with self.assertRaises(ServiceError):self.buy(board,offer)
        board=self.visit();offer=board['offers'][0]
        with self.store.connect() as db:db.execute('UPDATE city_visits SET created=? WHERE user_id=?',(time.time()-1801,self.a))
        with self.assertRaises(ServiceError):self.buy(board,offer)
        self.assertEqual(self.store.me(self.a),before)

    def test_funds_capacity_and_match_lock_roll_back_the_whole_purchase(self):
        board=self.visit();offer=board['offers'][0]
        with self.store.transaction() as db:
            p=self.store._profile(self.store._user(db,self.a));p['salvage']=0;self.store._save(db,self.a,p)
        before=self.store.me(self.a)
        with self.assertRaises(ServiceError):self.buy(board,offer)
        self.assertEqual(self.store.me(self.a),before)
        with self.store.transaction() as db:
            p=self.store._profile(self.store._user(db,self.a));p['salvage']=10000
            for i in range(3,FLEET_CAP):
                vessel=deepcopy(p['fleet_roster'][0]);vessel['id']=f'fixture-{i}';p['fleet_roster'].append(vessel)
            self.store._save(db,self.a,p)
        before=self.store.me(self.a)
        with self.assertRaisesRegex(ServiceError,'full'):self.buy(board,offer)
        self.assertEqual(self.store.me(self.a),before)
        self.duel()
        with self.assertRaisesRegex(ServiceError,'locked'):self.visit()
        with self.assertRaisesRegex(ServiceError,'locked'):self.buy(board,offer)

    def test_permanent_losses_are_authoritative_idempotent_and_do_not_erase_reserves(self):
        board=self.visit();recruits=[o for o in board['offers'] if o['kind']=='recruit']
        first=self.buy(board,recruits[0],'city-request-00000011')['ship_id']
        second=self.buy(board,recruits[1],'city-request-00000012')['ship_id']
        reserve=self.store.recruit(self.a,'dart','city-request-00000013')['ship_id']
        before=self.store.me(self.a);self.duel()
        # A host cannot remove a reserve or another commander's vessel by
        # including it in this match's casualty report.
        with self.assertRaises(ServiceError):self.store.finish_match('city-duel',1,{self.a:{'destroyed_ships':[reserve]}})
        self.assertEqual(self.store.me(self.a)['battles'],0)
        losses=[first,second,'issued-1',before['flagship_id']]
        result=self.store.finish_match('city-duel',1,{self.a:{'destroyed_ships':losses,'kills':1,'damage':125}})
        after=self.store.me(self.a);ids={s['id'] for s in after['fleet_roster']}
        self.assertNotIn(first,ids);self.assertNotIn(second,ids);self.assertNotIn('issued-1',ids)
        self.assertIn(reserve,ids);self.assertIn(before['flagship_id'],ids)
        self.assertEqual({x['id'] for x in after['fleet_losses']},{first,second,'issued-1'})
        self.assertEqual((after['battles'],after['wins'],after['total_kills']),(1,0,1))
        snapshot=deepcopy(after)
        self.assertTrue(self.store.finish_match('city-duel',1,{self.a:{'destroyed_ships':losses}})['already_settled'])
        self.assertEqual(Store(self.store.path,'test-only-key').me(self.a),snapshot)
        with self.store.connect() as db:self.assertEqual(db.execute('SELECT count(*) FROM fleet_loss_receipts').fetchone()[0],3)

    def test_a_defeated_fleet_can_continue_with_one_recoverable_flagship(self):
        before=self.store.me(self.a);self.duel()
        self.store.finish_match('city-duel',1,{self.a:{'destroyed_ships':before['battle_fleet']}})
        after=self.store.me(self.a)
        self.assertEqual(len(after['fleet_roster']),1)
        self.assertEqual(after['battle_fleet'],[after['flagship_id']])
        self.assertEqual(len(after['active_ships']),1)
        self.assertEqual(len(after['ship_classes']),3)  # legacy fitted loaner views
        self.duel('second-duel');self.store.finish_match('second-duel',-1,{})
        fresh=self.store.recruit(self.a,'dart','city-request-00000021')['ship_id']
        fitted=self.store.deploy(self.a,1,fresh)
        self.assertEqual(fitted['active_ships'],[after['flagship_id'],fresh])
        with self.assertRaises(ServiceError):self.store.equip(self.a,2,'engine','engine_standard')

    def test_an_entire_npc_lineup_loss_recovers_a_reserved_flagship(self):
        npc=self.store.recruit(self.a,'dart','city-request-00000031')['ship_id']
        self.store.deploy(self.a,0,npc)
        before=self.store.me(self.a)
        self.assertNotIn(before['flagship_id'],before['battle_fleet'])
        self.duel();self.store.finish_match('city-duel',1,{self.a:{'destroyed_ships':before['battle_fleet']}})
        after=self.store.me(self.a)
        self.assertEqual(after['battle_fleet'],[before['flagship_id']])
        self.assertEqual(len(after['fleet_roster']),1)

if __name__=='__main__':unittest.main()
