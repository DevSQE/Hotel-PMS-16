/* =====================================================================
   LOP GIAO DIEN MAY TINH (Windows desktop) — chi thay lop hien thi.
   Du lieu, bang gia, hoa don, kho, khai bao... dung nguyen logic ben tren.
   ===================================================================== */
const APP_VERSION='1.0.0-demo';
const $=id=>document.getElementById(id);
const BROWSER=typeof document.querySelector==='function';
const IC={
 dash:'<rect x="3" y="3" width="7" height="9" rx="1"/><rect x="14" y="3" width="7" height="5" rx="1"/><rect x="14" y="12" width="7" height="9" rx="1"/><rect x="3" y="16" width="7" height="5" rx="1"/>',
 bed:'<path d="M2 18v-8a2 2 0 0 1 2-2h16a2 2 0 0 1 2 2v8"/><path d="M2 14h20"/><path d="M6 14v-3a2 2 0 0 1 2-2h3a2 2 0 0 1 2 2v3"/><path d="M2 18v2M22 18v2"/>',
 cal:'<rect x="3" y="4" width="18" height="18" rx="2"/><path d="M16 2v4M8 2v4M3 10h18"/>',
 key:'<circle cx="8" cy="15" r="4"/><path d="M10.8 12.2 20 3M17 6l3 3M14 9l2 2"/>',
 users:'<path d="M16 21v-2a4 4 0 0 0-4-4H6a4 4 0 0 0-4 4v2"/><circle cx="9" cy="7" r="4"/><path d="M22 21v-2a4 4 0 0 0-3-3.9M16 3.1a4 4 0 0 1 0 7.8"/>',
 tag:'<path d="M20.6 13.4 13.4 20.6a2 2 0 0 1-2.8 0L2 12V2h10l8.6 8.6a2 2 0 0 1 0 2.8z"/><circle cx="7" cy="7" r="1.2"/>',
 cup:'<path d="M17 8h1a4 4 0 0 1 0 8h-1"/><path d="M3 8h14v9a4 4 0 0 1-4 4H7a4 4 0 0 1-4-4z"/><path d="M6 2v3M10 2v3M14 2v3"/>',
 file:'<path d="M14 2H6a2 2 0 0 0-2 2v16a2 2 0 0 0 2 2h12a2 2 0 0 0 2-2V8z"/><path d="M14 2v6h6M8 13h8M8 17h8"/>',
 receipt:'<path d="M5 2h14v20l-3-2-2 2-2-2-2 2-2-2-3 2z"/><path d="M9 7h6M9 11h6M9 15h4"/>',
 wallet:'<rect x="2" y="5" width="20" height="15" rx="2"/><path d="M2 10h20M16 15h2"/>',
 shield:'<path d="M12 2 4 5v6c0 5 3.4 9.3 8 11 4.6-1.7 8-6 8-11V5z"/><path d="m9 12 2 2 4-4"/>',
 chart:'<path d="M3 3v18h18"/><path d="M7 15v3M12 9v9M17 5v13"/>',
 usercog:'<circle cx="9" cy="7" r="4"/><path d="M3 21v-2a4 4 0 0 1 4-4h4"/><circle cx="18" cy="17" r="2.5"/><path d="M18 12.5v1.5M18 20v1.5M13.5 17H15M21 17h1.5"/>',
 cog:'<circle cx="12" cy="12" r="3"/><path d="M12 2v3M12 19v3M2 12h3M19 12h3M4.9 4.9 7 7M17 17l2.1 2.1M4.9 19.1 7 17M17 7l2.1-2.1"/>',
 search:'<circle cx="11" cy="11" r="7"/><path d="m21 21-4.3-4.3"/>',
 bell:'<path d="M6 8a6 6 0 0 1 12 0c0 7 3 9 3 9H3s3-2 3-9"/><path d="M10.3 21a1.9 1.9 0 0 0 3.4 0"/>',
 left:'<path d="m11 17-5-5 5-5M18 17l-5-5 5-5"/>',right:'<path d="m13 17 5-5-5-5M6 17l5-5-5-5"/>',
 out:'<path d="M9 21H5a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2h4"/><path d="m16 17 5-5-5-5M21 12H9"/>',
 plus:'<path d="M12 5v14M5 12h14"/>',printer:'<path d="M6 9V2h12v7"/><rect x="6" y="14" width="12" height="8"/><path d="M6 18H4a2 2 0 0 1-2-2v-5a2 2 0 0 1 2-2h16a2 2 0 0 1 2 2v5a2 2 0 0 1-2 2h-2"/>',
 down:'<path d="M12 3v12m0 0 4-4m-4 4-4-4M4 21h16"/>',alert:'<path d="m10.3 3.9-8.5 14.7A2 2 0 0 0 3.5 21.6h17a2 2 0 0 0 1.7-3L13.7 3.9a2 2 0 0 0-3.4 0z"/><path d="M12 9v4M12 17h.01"/>',
 clock:'<circle cx="12" cy="12" r="9"/><path d="M12 7v5l3 2"/>',check:'<path d="m5 12 5 5L20 7"/>',trend:'<path d="m3 17 6-6 4 4 8-8M15 7h6v6"/>',
 coin:'<circle cx="12" cy="12" r="9"/><path d="M15 9.5c-.5-1-1.6-1.5-3-1.5-1.7 0-3 .8-3 2s1.3 1.7 3 2 3 .8 3 2-1.3 2-3 2c-1.4 0-2.5-.5-3-1.5M12 6v2M12 16v2"/>',
 home:'<path d="M3 21V8l9-5 9 5v13"/><path d="M9 21v-6h6v6"/>',lock:'<rect x="4" y="11" width="16" height="10" rx="2"/><path d="M8 11V7a4 4 0 0 1 8 0v4"/>',
 edit:'<path d="M12 20h9M16.5 3.5a2.1 2.1 0 0 1 3 3L7 19l-4 1 1-4z"/>',inbox:'<path d="M22 12h-6l-2 3h-4l-2-3H2"/><path d="M5.5 5.1 2 12v6a2 2 0 0 0 2 2h16a2 2 0 0 0 2-2v-6l-3.5-6.9A2 2 0 0 0 16.8 4H7.2a2 2 0 0 0-1.7 1.1z"/>',
 box:'<path d="m21 8-9-5-9 5v8l9 5 9-5z"/><path d="m3 8 9 5 9-5M12 13v8"/>',eye:'<path d="M2 12s4-7 10-7 10 7 10 7-4 7-10 7S2 12 2 12z"/><circle cx="12" cy="12" r="3"/>'
};
const icon=(n,c)=>`<svg class="i ${c||''}" viewBox="0 0 24 24" aria-hidden="true">${IC[n]||''}</svg>`;

/* ---------- dieu huong ---------- */
const NAVI=[
 {g:'Tổng quan',k:'tong-quan',ic:'dash',lb:'Dashboard'},
 {g:'Vận hành',k:'phong',ic:'bed',lb:'Quản lý phòng'},
 {k:'dat-phong',ic:'cal',lb:'Đặt phòng'},
 {k:'nhan-tra',ic:'key',lb:'Nhận / Trả phòng'},
 {k:'khach-hang',ic:'users',lb:'Khách hàng'},
 {k:'luu-tru',ic:'shield',lb:'Khai báo lưu trú',badge:()=>declPending().length},
 {g:'Kinh doanh',k:'bang-gia',ic:'tag',lb:'Bảng giá',owner:true},
 {k:'mini-bar',ic:'cup',lb:'Đồ uống & Mini-bar'},
 {k:'thue-thang',ic:'file',lb:'Thuê theo tháng'},
 {k:'hoa-don',ic:'receipt',lb:'Hoá đơn & Thanh toán'},
 {k:'thu-chi',ic:'wallet',lb:'Thu chi'},
 {k:'bao-cao',ic:'chart',lb:'Báo cáo',owner:true},
 {g:'Hệ thống',k:'nguoi-dung',ic:'usercog',lb:'Người dùng',owner:true},
 {k:'cai-dat',ic:'cog',lb:'Cài đặt',owner:true}
];
Object.assign(TITLES,{'nhan-tra':'Nhận / Trả phòng','bang-gia':'Bảng giá','hoa-don':'Hoá đơn & Thanh toán',
  'nguoi-dung':'Quản lý người dùng','phong':'Quản lý phòng','thue-thang':'Thuê theo tháng','mini-bar':'Đồ uống & Mini-bar'});
const groupOf=k=>{let g='';for(const n of NAVI){if(n.g)g=n.g;if(n.k===k)return g;}return '';};
function renderNavDesk(){
  let h='';
  NAVI.forEach(n=>{
    if(n.owner&&!isOwner()) return;
    if(n.g) h+=`<div class="ng">${n.g}</div>`;
    const b=n.badge?n.badge():0;
    h+=`<button class="ni ${VIEW===n.k?'on':''}" data-tip="${n.lb}" onclick="go('${n.k}')">${icon(n.ic)}<span class="lb">${n.lb}</span>${b?`<span class="nb">${b}</span>`:''}</button>`;
  });
  $('nav').innerHTML=h;
}
function go(k){
  const n=NAVI.find(x=>x.k===k);
  if(n&&n.owner&&!isOwner()){toast('Chỉ chủ nhà nghỉ xem được mục này','err');return;}
  VIEW=k; closeSheet(); gsHide(); closeNotif();
  if(BROWSER){ $('app').innerHTML=skeleton(); const c=$('app'); if(c.parentNode) c.parentNode.scrollTop=0; setTimeout(render,120); }
  else render();
}
function skeleton(){
  return `<div class="kpis">${[1,2,3,4].map(()=>'<div class="sk" style="height:112px"></div>').join('')}</div>
   <div class="g21" style="margin-top:18px"><div class="sk" style="height:300px"></div><div class="sk" style="height:300px"></div></div>`;
}
function toggleSide(){ $('appShell').classList.toggle('col'); try{localStorage.setItem('mhp_col',$('appShell').classList.contains('col')?'1':'')}catch(e){} drawShellIcons(); }
function drawShellIcons(){
  const col=$('appShell').classList.contains('col');
  $('colIc').innerHTML=icon(col?'right':'left'); $('outIc').innerHTML=icon('out');
  $('gsIc').innerHTML=icon('search'); $('bellIc').innerHTML=icon('bell');
}

/* ---------- toast / dialog / xac nhan ---------- */
function toast(m,kind){const t=$('toast');t.textContent=m;t.classList.add('on');
  if(kind==='err')t.classList.add('err'); else t.classList.remove('err');
  clearTimeout(toastT);toastT=setTimeout(()=>t.classList.remove('on'),kind==='err'?3200:2400);}
function dialog(title,body,foot,opt){
  $('mdT').textContent=title; $('mdB').innerHTML=body; $('mdF').innerHTML=foot||'';
  $('mdF').style.display=foot?'flex':'none';
  $('mdBox').className='box'+(opt&&opt.sm?' sm':'');
  $('md').classList.add('on');
}
function closeDialog(){ $('md').classList.remove('on'); }
function closeSheet(){
  $('sh').classList.remove('on'); $('ov').classList.remove('on'); closeDialog();
}
let CFN=null;
function confirmDlg(title,msg,okLabel,onOk,danger){
  CFN=onOk;
  dialog(title,`<div style="font-size:14px;line-height:1.6">${msg}</div>`,
    `<button class="btn sec" onclick="closeDialog()">Huỷ</button>
     <button class="btn ${danger?'dgr':''}" onclick="confirmOk()">${okLabel}</button>`,{sm:true});
}
function confirmOk(){ const f=CFN; CFN=null; closeDialog(); if(f) f(); }
/* nut co trang thai dang xu ly */
function withLoading(btn,fn,ms){
  if(!btn||!BROWSER){ fn(); return; }
  btn.classList.add('loading'); setTimeout(()=>{ btn.classList.remove('loading'); fn(); },ms||450);
}
function emptyState(ic,title,msg,action){
  return `<div class="empty"><div class="eic">${icon(ic||'inbox')}</div><b>${title}</b><div>${msg||''}</div>${action||''}</div>`;
}

/* ---------- tim kiem toan cuc ---------- */
function gsHide(){ const r=$('gsRes'); if(r) r.classList.remove('on'); }
function gsRun(q){
  q=(q||'').trim().toLowerCase(); const box=$('gsRes');
  if(!q){ box.classList.remove('on'); return; }
  const rooms=ROOMS.filter(r=>r.code.toLowerCase().includes(q)).slice(0,5);
  const cs=CUST.filter(c=>!c.sys&&(c.n.toLowerCase().includes(q)||(c.p||'').replace(/\s/g,'').includes(q.replace(/\s/g,''))||(c.cccd||'').includes(q))).slice(0,5);
  const bs=BOOK.filter(b=>('dp-'+b.id).includes(q)||C(b.cust).n.toLowerCase().includes(q)).slice(0,4);
  const iv=INV.filter(i=>('hd-'+i.id).includes(q)).slice(0,3);
  let h='';
  if(rooms.length) h+=`<div class="g">Phòng</div>`+rooms.map(r=>`<button onmousedown="gsGo('room','${r.code}')"><span class="av">${rtag(r.code)}</span><span><b>${r.code}</b><span class="muted small" style="display:block">${ST_LB[r.status]}</span></span></button>`).join('');
  if(cs.length) h+=`<div class="g">Khách hàng</div>`+cs.map(c=>`<button onmousedown="gsGo('cust',${c.id})"><span class="av">${initials(c.n)}</span><span><b>${esc(c.n)}</b><span class="muted small" style="display:block">${esc(c.p||'—')}</span></span></button>`).join('');
  if(bs.length) h+=`<div class="g">Đặt phòng</div>`+bs.map(b=>`<button onmousedown="gsGo('book',${b.id})"><span class="av">${icon('cal','sm')}</span><span><b>DP-${b.id} · ${esc(C(b.cust).n)}</b><span class="muted small" style="display:block">${b.room} · ${dtm(b.in)}</span></span></button>`).join('');
  if(iv.length&&isOwner()||iv.length) h+=`<div class="g">Hoá đơn</div>`+iv.map(i=>`<button onmousedown="gsGo('inv',${i.id})"><span class="av">${icon('receipt','sm')}</span><span><b>HD-${i.id}</b><span class="muted small" style="display:block">${dt(i.day)} · ${vnd(i.total)}</span></span></button>`).join('');
  box.innerHTML=h||`<div class="empty" style="padding:22px"><b>Không tìm thấy</b>Thử tên khách, số phòng hoặc mã DP-/HD-</div>`;
  box.classList.add('on');
}
function gsGo(t,id){
  gsHide(); $('gsIn').value='';
  if(t==='room'){ VIEW='phong'; render(); openRoom(id); }
  else if(t==='cust'){ CUSEL=id; VIEW='khach-hang'; render(); }
  else if(t==='book'){ VIEW='dat-phong'; render(); openBook(id); }
  else if(t==='inv'){ VIEW='hoa-don'; render(); openInvoice(id); }
}

/* ---------- canh bao / thong bao ---------- */
function alerts(){
  const a=[]; const own=isOwner();
  BOOK.filter(b=>BK_ACTIVE.includes(b.status)&&sameDay(b.in,NOW)).forEach(b=>a.push({sv:'l',t:'Khách đến hôm nay',d:`${C(b.cust).n} · ${b.room} · ${hm(b.in)}`,go:"go('nhan-tra')"}));
  STAYS.filter(s=>!s.out&&sameDay(s.exp,NOW)).forEach(s=>a.push({sv:s.exp<NOW?'h':'m',t:s.exp<NOW?'Quá giờ trả phòng':'Trả phòng hôm nay',d:`${s.room} · ${C(s.cust).n} · ${hm(s.exp)}`,go:"go('nhan-tra')"}));
  if(own){ const dl=INV.filter(i=>i.total>i.paid&&(NOW-i.day)>864e5*2);
    if(dl.length) a.push({sv:'h',t:`${dl.length} hoá đơn còn nợ quá 2 ngày`,d:`Tổng ${vnd(dl.reduce((t,i)=>t+i.total-i.paid,0))}`,go:"HDF='no';go('hoa-don')"}); }
  lowStock().forEach(p=>a.push({sv:'m',t:'Tồn kho đồ uống thấp',d:`${p.n}: còn ${p.stock} (tối thiểu ${p.min})`,go:"go('mini-bar')"}));
  CONTR.filter(c=>c.end>NOW&&(c.end-NOW)<=D(30)).forEach(c=>a.push({sv:'m',t:'Hợp đồng thuê tháng sắp hết hạn',d:`${c.code} · ${c.room} · ${rel(c.end)}`,go:"go('thue-thang')"}));
  const ov=declOver(), pe=declPending().filter(d=>!(d.deadline<NOW));
  if(ov.length) a.push({sv:'h',t:`${ov.length} khai báo lưu trú quá hạn`,d:'Cần khai ngay trên cổng Công an',go:"go('luu-tru')"});
  if(pe.length) a.push({sv:'m',t:`${pe.length} khai báo lưu trú chưa xong`,d:'Hạn gần nhất '+rel(pe.sort((x,y)=>x.deadline-y.deadline)[0].deadline),go:"go('luu-tru')"});
  const o={h:0,m:1,l:2}; return a.sort((x,y)=>o[x.sv]-o[y.sv]);
}
function alertsHtml(list,max){
  list=max?list.slice(0,max):list;
  return list.length?list.map(x=>`<button class="al" onclick="${x.go};closeNotif()"><i class="sv ${x.sv}"></i><span><b>${esc(x.t)}</b><span>${esc(x.d)}</span></span></button>`).join('')
    :emptyState('check','Không có cảnh báo','Mọi việc đang ổn.');
}
function toggleNotif(e){ if(e) e.stopPropagation(); const n=$('notif');
  if(n.classList.contains('on')){closeNotif();return;}
  const a=alerts();
  n.innerHTML=`<div class="dd-h"><b>Thông báo</b><span class="ch ${a.some(x=>x.sv==='h')?'r':'n'}">${a.length} mục</span></div><div class="dd-b">${alertsHtml(a)}</div>`;
  n.classList.add('on'); }
function closeNotif(){ const n=$('notif'); if(n) n.classList.remove('on'); }

/* ---------- vo + router ---------- */
const USER_LB=()=>isOwner()?{n:'Nguyễn Văn A',r:'Chủ nhà nghỉ (Admin)',i:'NA'}:{n:'Lê Thị B',r:'Nhân viên lễ tân',i:'LB'};
function fmtClock(){
  const d=new Date(); const wd=['CN','Th 2','Th 3','Th 4','Th 5','Th 6','Th 7'][d.getDay()];
  $('clkT').textContent=hm(d); $('clkD').textContent=`${wd}, ${dt(d)}`;
}
const VIEWS={};
function render(){
  const V=VIEWS[VIEW]||(()=>vDashboard);
  const fn={'tong-quan':vDashboard,'phong':vRooms,'dat-phong':vBookings,'nhan-tra':vFrontDesk,'khach-hang':vCustomers,
    'luu-tru':vResidence,'bang-gia':vPricing,'mini-bar':vMinibar,'thue-thang':vMonthly,'hoa-don':vInvoices,
    'thu-chi':vFinance,'bao-cao':vReports,'nguoi-dung':vUsers,'cai-dat':vSettings}[VIEW]||vDashboard;
  const owner=NAVI.find(n=>n.k===VIEW);
  if(owner&&owner.owner&&!isOwner()){ VIEW='tong-quan'; return render(); }
  $('app').innerHTML=fn();
  if(VIEW==='cai-dat'){ PV=null; if($('portalMsg')) drawPortalMsg(); }
  $('hdT').textContent=TITLES[VIEW]||'Dashboard';
  const g=groupOf(VIEW);
  $('bc').innerHTML=`${esc(SET.hotel_name)} › ${g&&g!==TITLES[VIEW]?g+' › ':''}<b>${TITLES[VIEW]||'Dashboard'}</b>`;
  const u=USER_LB();
  $('roleBtn').innerHTML=`<span class="av2">${u.i}</span><span style="text-align:left"><b>${u.n}</b><span>${isOwner()?'Chủ nhà nghỉ':'Nhân viên'}</span></span>`;
  $('meAv').textContent=u.i; $('meNm').textContent=u.n; $('meRl').textContent=u.r;
  $('hotelNm').textContent=SET.hotel_name; $('verT').textContent='v'+APP_VERSION; $('lgVer').textContent=APP_VERSION;
  const a=alerts().filter(x=>x.sv!=='l'), bn=$('bellN');
  bn.style.display=a.length?'flex':'none'; bn.textContent=a.length;
  renderNavDesk(); drawShellIcons(); if(BROWSER) fmtClock();
}

/* ---------- dang nhap / khoi dong ---------- */
function showLogin(){ $('login').style.display='flex'; $('appShell').style.visibility='hidden'; }
function enterApp(role){
  ROLE=role; try{localStorage.setItem('mhp_role',role);sessionStorage.setItem('mhp_in','1')}catch(e){}
  $('login').style.display='none'; $('appShell').style.visibility='visible';
  if(!isOwner()&&NAVI.find(n=>n.k===VIEW&&n.owner)) VIEW='tong-quan';
  render();
}
function quickLogin(r){ withLoading($('lgB'),()=>enterApp(r),350); }
function doLogin(){
  const u=($('lgU').value||'').trim(), p=$('lgP').value;
  if(!u||!p){ $('lgE').textContent='Nhập tên đăng nhập và mật khẩu'; return; }
  $('lgE').textContent='';
  withLoading($('lgB'),()=>enterApp(/nv|nhanvien|staff|le\./i.test(u)?'staff':'owner'),600);
}
function logout(){ confirmDlg('Đăng xuất','Bạn muốn đăng xuất khỏi ứng dụng?','Đăng xuất',()=>{
  try{sessionStorage.removeItem('mhp_in')}catch(e){} closeSheet(); showLogin(); }); }

if(BROWSER){
  document.addEventListener('keydown',e=>{
    if(e.key==='Escape'){ if($('md').classList.contains('on')) closeDialog(); else closeSheet(); closeNotif(); gsHide(); }
    if((e.ctrlKey||e.metaKey)&&e.key.toLowerCase()==='k'){ e.preventDefault(); $('gsIn').focus(); }
  });
  document.addEventListener('click',e=>{ if(!e.target.closest||!e.target.closest('.gs')) gsHide();
    if(e.target.closest&&!e.target.closest('#notif')&&!e.target.closest('.ib')) closeNotif(); });
  setInterval(fmtClock,20000);
  try{ if(localStorage.getItem('mhp_col')) $('appShell').classList.add('col'); }catch(e){}
}
