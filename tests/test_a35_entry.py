from pathlib import Path
import subprocess,tempfile
R=Path(__file__).resolve().parents[1]
old=(R/'tests/test_a33_entry.py').read_text()
head=old.split("head=r'''",1)[1].split("'''",1)[0]
head=head.replace('static int ui,','static int chart;static int ui,')+'\nvoid INBatteryChartColorStart(void){chart++;}\nvoid INWiFiCellularStart(void){}\n'
end=old.split("end=r'''",1)[1].split("'''",1)[0]
end=end.replace('assert(ui==1&&autolock==3);','assert(ui==1&&autolock==3&&chart==1);').replace('assert(ui==1&&autolock==3&&refresh==1);','assert(ui==1&&autolock==3&&refresh==1&&chart==1);').replace('PASS exact Entry.m','PASS a35 exact Entry.m chart only Preferences;')
s=(R/'addon/Entry.m').read_text().replace('__attribute__((constructor)) ','')
with tempfile.TemporaryDirectory() as d:
 p=Path(d)/'t.m';p.write_text(head+s+end)
 subprocess.run(['xcrun','clang','-fobjc-arc','-framework','Foundation',str(p),'-o',d+'/run'],check=True)
 subprocess.run([d+'/run'],check=True)
