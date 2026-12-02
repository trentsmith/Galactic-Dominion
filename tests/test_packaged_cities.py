"""Validate city modules/data from an exported server with isolated Python."""
import subprocess
import sys
from pathlib import Path

def main():
    folder=Path(sys.argv[1]).resolve()
    server=folder/'server'
    for name in ['service.py','cities.py','catalog.json','city_catalog.json']:
        assert (server/name).is_file(), f'Missing packaged city dependency: {name}'
    code='''
import importlib.util,sys,tempfile
from pathlib import Path
folder=Path(sys.argv[1])
spec=importlib.util.spec_from_file_location('isolated_galactic_service',folder/'service.py')
service=importlib.util.module_from_spec(spec);spec.loader.exec_module(service)
with tempfile.TemporaryDirectory() as tmp:
 store=service.Store(Path(tmp)/'cities.sqlite3','isolated-package-test-only')
 uid=store.register('Packaged_City','packaged-city-password')['profile']['user_id']
 with store.transaction() as db:
  p=store._profile(store._user(db,uid));p['salvage']=1000;store._save(db,uid,p)
 for planet in range(3):
  board=store.city_visit(uid,planet)['board']
  assert len(board['people'])==18 and len(board['offers'])==20
  receipt=store.city_buy(uid,board['visit_id'],board['offers'][0]['id'],'packaged-city-order-%016d'%planet)
  assert receipt['ship_id'] in receipt['profile']['battle_fleet']
 assert len(store.me(uid)['fleet_roster'])==6
print('PACKAGED_CITY_SERVICE_PASS: isolated Python, bundled modules/catalog, all three cities and persistent enlistment')
'''
    result=subprocess.run([sys.executable,'-I','-c',code,str(server)],text=True,stdout=subprocess.PIPE,stderr=subprocess.STDOUT,timeout=20)
    print(result.stdout)
    assert result.returncode==0 and 'PACKAGED_CITY_SERVICE_PASS' in result.stdout
if __name__=='__main__':main()
