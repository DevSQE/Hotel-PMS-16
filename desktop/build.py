import re,sys,io
R='/home/claude/mini-hotel-pms/'
src=open(R+'demo/index.html',encoding='utf-8').read()
a=src.index('<script>')+8; b=src.rindex('</script>')
js=src[a:b]
def sub1(old,new,cnt=1):
    global js
    assert js.count(old)>=1,('patch missing',old[:60]); js=js.replace(old,new,cnt)
sub1('function vSettings(','function vSettingsLegacy(')
sub1('function vReports(','function vReportsLegacy(')
sub1("rt:s.rt,tp:r.room_type,drink:0};","rt:s.rt,tp:r.room_type,cust:s.cust,room:s.room,stay:s.id,in:s.in,out:new Date(NOW),dep,\n            drink:ORD.filter(o=>o.stay===s.id&&o.status==='da_xac_nhan'&&!o.inv).reduce((t,o)=>t+ordTotal(o),0)};")
sub1("onclick=\"closeSheet();openCheckin('${b.room}')\"","onclick=\"startCheckinFromBook(${b.id})\"")
js=js.rstrip()
assert js.endswith('render();'); js=js[:-9]
L=''.join(open(R+f'desktop/layer{i}.js',encoding='utf-8').read()+'\n' for i in range(1,6))
init='''
/* ---------- khoi dong ---------- */
function bootApp(){
  let r=null; try{ if(sessionStorage.getItem('mhp_in')) r=localStorage.getItem('mhp_role')||'owner'; }catch(e){}
  const sp=$('splash'); setTimeout(()=>{ if(sp){ sp.classList.add('out'); setTimeout(()=>sp.remove(),400); } },BROWSER?900:0);
  if(r) enterApp(r); else { showLogin(); render(); $('appShell').style.visibility='hidden'; }
}
if(BROWSER) bootApp();
'''
css=open(R+'desktop/desktop.css',encoding='utf-8').read()
shell=open(R+'desktop/shell.html',encoding='utf-8').read()
head=src[:src.index('<style>')]
head=head.replace('Mini Hotel PMS 16 — Demo','Mini Hotel PMS 16 — Windows')
base=src[src.index('<style>')+7:src.index('</style>')]
html=head+'<style>'+css+'</style>\n</head>\n<body>\n'+shell+'\n<i id="hdS" style="display:none"></i>\n<script>'+js+'\n'+L+init+'</script>\n</body>\n</html>\n'
open(R+'desktop/index.html','w',encoding='utf-8').write(html)
open('/tmp/desk.js','w',encoding='utf-8').write(js+'\n'+L)
print(len(html))
