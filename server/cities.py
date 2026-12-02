"""Server-priced city arrivals. The client never supplies people, stock or prices."""
from copy import deepcopy
import json
from pathlib import Path
import secrets

_path = Path(__file__).with_name('city_catalog.json')
if not _path.exists(): _path = Path(__file__).resolve().parents[1] / 'resources/cities/city_catalog.json'
CONTENT = json.loads(_path.read_text())


def visit(planet, items, visit_id):
    rng = secrets.SystemRandom()
    board = dict(visit_id=visit_id, planet=planet, seed=rng.randrange(1, 2147483646), people=[], offers=[], sold=[])
    spots = list(range(18)); rng.shuffle(spots)
    for i in range(8):
        name = rng.choice(CONTENT['first_names']) + ' ' + rng.choice(CONTENT['last_names'])
        hull = rng.choice(CONTENT['hulls'])
        variant = 'variant_nexus_eldritch' if planet == 2 or (planet == 1 and rng.random() < .5) else 'variant_nexus_crimson'
        fitting = dict(engine='engine_standard', shield='shield_standard', weapon='weapon_standard', utility='utility_standard', crew='', variant=variant)
        cost = CONTENT['costs'][hull] + rng.randrange(-15, 36)
        grants = [variant]
        if rng.random() < .45:
            part = rng.choice(CONTENT['fittings']); fitting[items[part]['slot']] = part; grants.append(part); cost += 25
        offer = dict(id=f'recruit-{i}', kind='recruit', name=name, intro=rng.choice(CONTENT['greetings']), cost=cost, grants=grants,
                     vessel=dict(name=rng.choice(CONTENT['ship_names']), hull=hull, loadout=fitting, pilot_name=name,
                                 trait=deepcopy(rng.choice(CONTENT['traits'])), permadeath=True, source='NPC enlistment'))
        board['offers'].append(offer)
        board['people'].append(dict(id=f'person-{i}', name=name, kind='recruit', offer_id=offer['id'], spot=spots[i], intro=offer['intro']))
    parts = [x for x in items.values() if x['kind'] == 'component' and x['research_cost'] > 0 and x['rarity'] not in ['legendary', 'mythic']]
    for i in range(4):
        vendor_id = f'vendor-{i}'
        board['people'].append(dict(id=vendor_id, name=rng.choice(CONTENT['vendor_names']), kind='vendor', spot=spots[8+i],
                                    intro='Fresh stock from the latest convoy. These are reusable fitting schematics.'))
        for slot, item in enumerate(rng.sample(parts, 3)):
            board['offers'].append(dict(id=f'{vendor_id}-{slot}', kind='part', vendor_id=vendor_id, item=item['id'], name=item['display_name'], cost=max(15, round(item['research_cost'] * rng.uniform(.75, 1.25)))))
    for i in range(6):
        board['people'].append(dict(id=f'resident-{i}', name=rng.choice(CONTENT['first_names'])+' '+rng.choice(CONTENT['last_names']), kind='resident',
                                    spot=spots[12+i], intro=rng.choice(CONTENT['resident_lines'])))
    return board
