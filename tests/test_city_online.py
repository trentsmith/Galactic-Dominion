"""Exercise the real Godot city UI against a real local account service."""
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import threading

ROOT=Path(__file__).resolve().parents[1]
sys.path.insert(0,str(ROOT/'server'))
from service import Store,make_server

def main():
    with tempfile.TemporaryDirectory() as tmpdir:
        tmp=Path(tmpdir);store=Store(tmp/'city.sqlite3','city-test-only-key')
        uid=store.register('City_Walker','city-online-password')['profile']['user_id']
        with store.transaction() as db:
            p=store._profile(store._user(db,uid));p['salvage']=10000;store._save(db,uid,p)
        http=make_server(store,'127.0.0.1',0);threading.Thread(target=http.serve_forever,daemon=True).start()
        env=dict(os.environ,GD_API_URL=f'http://127.0.0.1:{http.server_port}',XDG_DATA_HOME=str(tmp/'data'),XDG_CONFIG_HOME=str(tmp/'config'),XDG_CACHE_HOME=str(tmp/'cache'))
        try:
            result=subprocess.run(['godot','--headless','--path',str(ROOT),'--script','res://tests/city_online_client.gd'],env=env,stdout=subprocess.PIPE,stderr=subprocess.STDOUT,text=True,timeout=60)
            Path('/tmp/gd47-online-city-client.log').write_text(result.stdout);print(result.stdout)
            assert result.returncode==0 and 'ONLINE_CITY_PASS' in result.stdout and 'SCRIPT ERROR' not in result.stdout and 'ERROR:' not in result.stdout
            p=store.me(uid);assert len(p['fleet_roster'])==4 and len(p['battle_fleet'])==4
            with store.connect() as db:assert db.execute('SELECT count(*) FROM city_receipts').fetchone()[0]==2
            print('CITY_ONLINE_INTEGRATION_PASS: walking UI, conversations, server-authoritative hiring/vendor prices, retry receipt and isolated local saves')
        finally:http.shutdown();http.server_close()
if __name__=='__main__':main()
