/* =====================================================================
   BIEU DO (SVG, khong thu vien) + DASHBOARD + SO DO PHONG
   ===================================================================== */
const COL={room:'#3978C6',drink:'#0F9D78',other:'#E6A23C',cash:'#0F9D78',navy:'#172B4D',gray:'#8B95A5'};
const short=v=>Math.abs(v)>=1e6?(v/1e6).toFixed(v%1e6?1:0).replace('.0','')+'tr':Math.abs(v)>=1e3?Math.round(v/1e3)+'k':String(Math.round(v));
function niceMax(v){ if(v<=0) return 1; const p=Math.pow(10,Math.floor(Math.log10(v))); const n=v/p; return (n<=1?1:n<=2?2:n<=5?5:10)*p; }
function chLine(labels,series){
  const W=640,H=230,pl=46,pr=14,pt=14,pb=28, mx=niceMax(Math.max(...series.flatMap(s=>s.vals),1));
  const X=i=>pl+(labels.length<2?0:i*(W-pl-pr)/(labels.length-1)), Y=v=>pt+(H-pt-pb)*(1-v/mx);
  let g=''; for(let k=0;k<=4;k++){ const v=mx*k/4,y=Y(v); g+=`<line class="gl" x1="${pl}" x2="${W-pr}" y1="${y}" y2="${y}"/><text class="ax" x="${pl-8}" y="${y+4}" text-anchor="end">${short(v)}</text>`; }
  const step=Math.ceil(labels.length/7); labels.forEach((l,i)=>{ if(i%step===0||i===labels.length-1) g+=`<text class="ax" x="${X(i)}" y="${H-8}" text-anchor="middle">${l}</text>`; });
  series.forEach((s,si)=>{
    const pts=s.vals.map((v,i)=>`${X(i).toFixed(1)},${Y(v).toFixed(1)}`);
    if(si===0&&s.area) g+=`<polygon points="${X(0)},${Y(0)} ${pts.join(' ')} ${X(s.vals.length-1)},${Y(0)}" fill="${s.color}" opacity=".08"/>`;
    g+=`<polyline points="${pts.join(' ')}" fill="none" stroke="${s.color}" stroke-width="2.4" stroke-linejoin="round" stroke-linecap="round"${s.dash?' stroke-dasharray="5 4"':''}/>`;
    const last=s.vals.length-1; g+=`<circle cx="${X(last)}" cy="${Y(s.vals[last])}" r="3.6" fill="#fff" stroke="${s.color}" stroke-width="2"/>`;
  });
  return `<svg viewBox="0 0 ${W} ${H}" role="img">${g}</svg>`;
}
function chBars(items,o){ o=o||{};
  const W=640,H=o.h||220,pl=46,pr=10,pt=14,pb=30, mx=niceMax(Math.max(...items.map(i=>i.v),1)), n=items.length, bw=Math.min(54,(W-pl-pr)/n*.56);
  let g=''; for(let k=0;k<=4;k++){ const v=mx*k/4,y=pt+(H-pt-pb)*(1-v/mx); g+=`<line class="gl" x1="${pl}" x2="${W-pr}" y1="${y}" y2="${y}"/><text class="ax" x="${pl-8}" y="${y+4}" text-anchor="end">${short(v)}</text>`; }
  items.forEach((it,i)=>{ const cx=pl+(i+.5)*(W-pl-pr)/n, h=(H-pt-pb)*it.v/mx, y=H-pb-h;
    g+=`<rect x="${cx-bw/2}" y="${y}" width="${bw}" height="${Math.max(h,0)}" rx="5" fill="${it.c||o.color||COL.room}"/>`;
    g+=`<text class="ax" x="${cx}" y="${H-10}" text-anchor="middle">${esc(it.lb)}</text>`;
    if(it.v>0) g+=`<text class="ax" x="${cx}" y="${y-5}" text-anchor="middle" style="fill:#172B4D;font-weight:600">${short(it.v)}</text>`; });
  return `<svg viewBox="0 0 ${W} ${H}" role="img">${g}</svg>`;
}
function chHBars(items,fmt){
  const mx=Math.max(...items.map(i=>i.v),1);
  return `<div style="display:flex;flex-direction:column;gap:11px">${items.map(i=>`<div>
    <div class="row sp small" style="margin-bottom:4px"><span>${esc(i.lb)}</span><b class="num">${fmt?fmt(i.v):i.v}</b></div>
    <div class="bar2"><i style="width:${Math.max(3,i.v/mx*100)}%;background:${i.c||COL.drink}"></i></div></div>`).join('')}</div>`;
}
function chDonut(parts,center){
  const tot=parts.reduce((t,p)=>t+p.v,0)||1, R=62,r=40,cx=80,cy=80; let a0=-Math.PI/2, g='';
  parts.filter(p=>p.v>0).forEach(p=>{ const a1=a0+p.v/tot*2*Math.PI-(parts.filter(x=>x.v>0).length>1?.02:0), lg=a1-a0>Math.PI?1:0;
    const P=(a,rr)=>`${(cx+rr*Math.cos(a)).toFixed(2)} ${(cy+rr*Math.sin(a)).toFixed(2)}`;
    g+= (a1-a0)>6.2? `<circle cx="${cx}" cy="${cy}" r="${(R+r)/2}" fill="none" stroke="${p.c}" stroke-width="${R-r}"/>`
      :`<path d="M${P(a0,R)} A${R} ${R} 0 ${lg} 1 ${P(a1,R)} L${P(a1,r)} A${r} ${r} 0 ${lg} 0 ${P(a0,r)}Z" fill="${p.c}"/>`;
    a0=a1+.02; });
  if(!parts.some(p=>p.v>0)) g=`<circle cx="${cx}" cy="${cy}" r="${(R+r)/2}" fill="none" stroke="#EEF2F7" stroke-width="${R-r}"/>`;
  return `<svg viewBox="0 0 160 160" style="width:150px;height:150px;flex:none">${g}<text x="80" y="78" text-anchor="middle" style="font-size:22px;font-weight:700;fill:#172B4D">${center[0]}</text><text x="80" y="96" text-anchor="middle" style="font-size:10.5px;fill:#64748B">${center[1]}</text></svg>`;
}
const legend=items=>`<div class="legend">${items.map(i=>`<span><i style="background:${i.c}"></i>${esc(i.lb)}</span>`).join('')}</div>`;
const delta=(a,b)=>{ if(!b) return '<span class="muted">— so với hôm qua</span>'; const p=Math.round((a-b)/b*100);
  return `<span class="${p>=0?'tr-up':'tr-dn'}">${p>=0?'▲':'▼'} ${Math.abs(p)}%</span> <span class="muted">so với hôm qua</span>`; };

/* ---------- tach doanh thu phong / do uong ---------- */
const invDrink=i=>i.drink||0;
const invRoom=i=>i.sub-invDrink(i);
const revRoomOn=d=>INV.filter(i=>sameDay(i.day,d)).reduce((t,i)=>t+invRoom(i),0);
const revDrinkOn=d=>INV.filter(i=>sameDay(i.day,d)).reduce((t,i)=>t+invDrink(i),0);
const YEST=()=>new Date(+NOW-D(1));

function kpi(ic,lb,val,sub,cls){ return `<div class="kpi ${cls||''}"><div class="ico">${icon(ic)}</div><div class="lb">${lb}</div><div class="vl num">${val}</div><div class="sub">${sub||'&nbsp;'}</div></div>`; }

function vDashboard(){
  const own=isOwner(), tot=ROOMS.length, av=roomCount('trong'), oc=roomCount('dang_thue'), rs=roomCount('da_dat');
  const occPct=Math.round(oc/Math.max(tot-roomCount('bao_tri'),1)*100);
  let h=`<div class="page-h"><div><h2>Xin chào, ${USER_LB().n.split(' ').slice(-1)[0]}</h2><p>${esc(SET.hotel_name)} · ${dt(NOW)} — tình hình hôm nay</p></div>
    <div class="tools"><button class="btn" onclick="openCheckinPick()">${icon('key','sm')} Nhận phòng</button>
      <button class="btn sec" onclick="openNewBook()">${icon('cal','sm')} Đặt phòng</button>
      <button class="btn sec" onclick="go('mini-bar')">${icon('cup','sm')} Bán đồ uống</button></div></div>`;
  h+=`<div class="kpis">${kpi('home','Tổng số phòng',tot,`${roomCount('bao_tri')} đang bảo trì`,'gy')}
    ${kpi('check','Phòng trống',av,'sẵn sàng đón khách','ok')}
    ${kpi('bed','Đang có khách',oc,`công suất ${occPct}%`)}
    ${kpi('cal','Đã đặt trước',rs,'giữ chỗ hôm nay','am')}</div>`;
  if(own){
    const rr=revRoomOn(NOW), dr=revDrinkOn(NOW), cs=colOn(NOW), db=debtTotal();
    h+=`<div class="kpis" style="margin-top:16px">
      ${kpi('coin','Doanh thu phòng hôm nay',vnd(rr),delta(rr,revRoomOn(YEST())))}
      ${kpi('cup','Doanh thu đồ uống hôm nay',vnd(dr),delta(dr,revDrinkOn(YEST())),'ok')}
      ${kpi('wallet','Thực thu hôm nay',vnd(cs),delta(cs,colOn(YEST())),'ok')}
      ${kpi('alert','Công nợ phải thu',vnd(db),`${INV.filter(i=>i.total>i.paid).length} hoá đơn chưa đủ`,db?'rd':'gy')}</div>`;
  }
  /* bieu do + canh bao */
  const days=[...Array(14)].map((_,i)=>new Date(+NOW-D(13-i))), lab=days.map(d=>p2(d.getDate())+'/'+p2(d.getMonth()+1));
  const al=alerts();
  h+=`<div class="g21" style="margin-top:18px">`;
  if(own){
    h+=`<div class="card"><div class="card-h"><h3>Doanh thu ghi nhận và thực thu · 14 ngày</h3>${legend([{lb:'Doanh thu ghi nhận',c:COL.room},{lb:'Thực thu',c:COL.cash}])}</div>
      <div class="ch-wrap">${chLine(lab,[{vals:days.map(d=>revOn(d)),color:COL.room,area:true},{vals:days.map(d=>colOn(d)),color:COL.cash,dash:true}])}</div></div>`;
  }else{
    h+=`<div class="card"><div class="card-h"><h3>Tình trạng phòng</h3></div><div class="pad">
      <div class="stat">${['trong','dang_thue','da_dat','dang_ve_sinh','bao_tri'].map(s=>({s,n:roomCount(s)})).filter(x=>x.n).map(x=>`<i style="flex:${x.n};background:${ST_CL[x.s]}"></i>`).join('')}</div>
      <div class="leg">${['trong','dang_thue','da_dat','dang_ve_sinh','bao_tri'].map(s=>`<span><i class="dot" style="background:${ST_CL[s]}"></i>${ST_LB[s]} ${roomCount(s)}</span>`).join('')}</div></div></div>`;
  }
  h+=`<div class="card"><div class="card-h"><h3>Cảnh báo vận hành</h3><span class="ch ${al.some(x=>x.sv==='h')?'r':al.length?'y':'g'}">${al.length}</span></div>
    <div style="margin-top:10px;max-height:300px;overflow:auto">${alertsHtml(al,8)}</div></div></div>`;
  if(own){
    const m0=INV.filter(i=>sameMonth(i.day,NOW)), rm=m0.reduce((t,i)=>t+invRoom(i),0), dm=m0.reduce((t,i)=>t+invDrink(i),0);
    const sold={}; ORD.filter(o=>o.status==='da_xac_nhan').forEach(o=>o.items.forEach(i=>{ const p=P(i.p); const k=p?p.n:'Khác'; sold[k]=(sold[k]||0)+itemPrice(i)*i.q; }));
    const top=Object.entries(sold).sort((a,b)=>b[1]-a[1]).slice(0,6).map(([lb,v])=>({lb,v}));
    const mons=[2,1,0].map(k=>{ const d=new Date(NOW.getFullYear(),NOW.getMonth()-k,1); return {lb:p2(d.getMonth()+1)+'/'+d.getFullYear(),v:INV.filter(i=>i.day.getMonth()===d.getMonth()&&i.day.getFullYear()===d.getFullYear()).reduce((t,i)=>t+i.sub-i.disc,0),c:k===0?COL.room:'#9DBEE6'}; });
    h+=`<div class="g3" style="margin-top:18px">
      <div class="card"><div class="card-h"><h3>Doanh thu theo nhóm · tháng này</h3></div><div class="ch-wrap row" style="gap:16px">
        ${chDonut([{v:rm,c:COL.room},{v:dm,c:COL.drink}],[short(rm+dm),'tổng'])}
        <div style="flex:1"><div class="small" style="margin-bottom:9px"><i class="dot" style="background:${COL.room}"></i> Phòng <b class="num" style="float:right">${vnd(rm)}</b></div>
          <div class="small" style="margin-bottom:9px"><i class="dot" style="background:${COL.drink}"></i> Đồ uống <b class="num" style="float:right">${vnd(dm)}</b></div>
          <div class="xs muted">Dịch vụ khác: chưa phát sinh</div></div></div></div>
      <div class="card"><div class="card-h"><h3>Công suất phòng hôm nay</h3></div><div class="ch-wrap row" style="gap:16px">
        ${chDonut([{v:oc,c:'#3978C6'},{v:rs,c:'#E6A23C'},{v:roomCount('dang_ve_sinh'),c:'#8B95A5'},{v:roomCount('bao_tri'),c:'#DC5252'},{v:av,c:'#0F9D78'}],[occPct+'%','công suất'])}
        <div style="flex:1" class="small">${['dang_thue','trong','da_dat','dang_ve_sinh','bao_tri'].map(s=>`<div style="margin-bottom:7px"><i class="dot" style="background:${ST_CL[s]}"></i> ${ST_LB[s]}<b class="num" style="float:right">${roomCount(s)}</b></div>`).join('')}</div></div></div>
      <div class="card"><div class="card-h"><h3>Đồ uống bán chạy</h3></div><div class="ch-wrap" style="padding-top:16px">
        ${top.length?chHBars(top,vnd):emptyState('cup','Chưa có đơn đồ uống','Doanh thu theo mặt hàng sẽ hiện ở đây.')}</div></div></div>
      <div class="card" style="margin-top:18px"><div class="card-h"><h3>So sánh doanh thu ghi nhận theo tháng</h3><span class="xs muted">dữ liệu mẫu</span></div>
        <div class="ch-wrap">${chBars(mons,{h:200})}</div></div>`;
  }
  return h;
}

/* ---------- so do phong ---------- */
let RFLT={floor:'all',type:'all',status:'all',q:''};
function setRoomFlt(k,v){ RFLT[k]=v; render(); }
function roomGuest(r){
  const s=stayOf(r.code), ctr=r.contract?CONTR.find(x=>x.id===r.contract):null;
  if(ctr) return {n:C(ctr.cust).n,sub:'Thuê tháng · hết hạn '+dt(ctr.end)};
  if(s) return {n:C(s.cust).n,s};
  const b=BOOK.filter(x=>x.room===r.code&&BK_ACTIVE.includes(x.status)).sort((a,b)=>a.in-b.in)[0];
  if(b&&r.status==='da_dat') return {n:C(b.cust).n,sub:'Đặt '+dtm(b.in),b};
  return null;
}
function rmCard(r){
  const g=roomGuest(r), s=g&&g.s, nd=s?DECL.filter(d=>d.stay===s.id&&d.status==='chua_khai').length:0;
  let est='';
  if(s){ const pr=calcPrice(r.code,s.rt,s.in,NOW,s.guests,s.exp), dk=ORD.filter(o=>o.stay===s.id&&o.status==='da_xac_nhan'&&!o.inv).reduce((t,o)=>t+ordTotal(o),0);
    est=`<div class="rl">${icon('clock','sm')} Nhận ${hm(s.in)} · Trả ${s.exp>=NOW?'dự kiến':'<b class="debt">quá giờ</b>'} ${hm(s.exp)}${sameDay(s.exp,NOW)?'':' '+p2(s.exp.getDate())+'/'+p2(s.exp.getMonth()+1)}</div>
      <div class="rl">${icon('coin','sm')} Tạm tính <b class="num" style="color:var(--tx)">${pr.ok?vnd(pr.sub+dk):'—'}</b></div>`; }
  return `<button class="rm" onclick="openRoom('${esc(r.code).replace(/'/g,"\\'")}')">
    <i class="bar" style="background:${ST_CL[r.status]}"></i>
    <div class="rc">${esc(r.code)}</div><div class="rt">${r.room_type==='doi'?'Phòng đôi':'Phòng đơn'} · tối đa ${r.max_guests}</div>
    <span class="st ch" style="background:${ST_CL[r.status]}1f;color:${ST_CL[r.status]}"><i class="dot" style="background:${ST_CL[r.status]}"></i>${ST_LB[r.status]}</span>
    <div class="rg" style="color:${g?'var(--tx)':'var(--tx3)'}">${g?esc(g.n):(r.status==='trong'?'Sẵn sàng':r.status==='dang_ve_sinh'?'Đang dọn':r.note?esc(r.note):'—')}</div>
    ${s?est:g&&g.sub?`<div class="rl">${esc(g.sub)}</div>`:''}
    ${nd?`<span class="flag" data-tip="${nd} người chưa khai báo">${nd}</span>`:''}</button>`;
}
function rmGridHtml(){
  const q=RFLT.q.trim().toLowerCase();
  const list=ROOMS.filter(r=>(RFLT.floor==='all'||r.floor==RFLT.floor)&&(RFLT.type==='all'||r.room_type===RFLT.type)&&(RFLT.status==='all'||r.status===RFLT.status)
    &&(!q||r.code.toLowerCase().includes(q)||(roomGuest(r)&&roomGuest(r).n.toLowerCase().includes(q))));
  if(!list.length) return emptyState('search','Không có phòng phù hợp','Thử bỏ bớt bộ lọc.',`<button class="btn sec sm" style="margin-top:12px" onclick="RFLT={floor:'all',type:'all',status:'all',q:''};render()">Xoá bộ lọc</button>`);
  return [...new Set(list.map(r=>r.floor))].sort((a,b)=>a-b).map(f=>`<div class="floor"><div class="floor-h">Tầng ${f} · ${list.filter(r=>r.floor===f).length} phòng</div><div class="grid">${list.filter(r=>r.floor===f).map(rmCard).join('')}</div></div>`).join('');
}
function rmFilterLive(v){ RFLT.q=v; $('rmGrid').innerHTML=rmGridHtml(); }
function vRooms(){
  const floors=[...new Set(ROOMS.map(r=>r.floor))].sort((a,b)=>a-b);
  const seg=(k,opts)=>`<div class="seg">${opts.map(([v,l])=>`<button class="${RFLT[k]==v?'on':''}" onclick="setRoomFlt('${k}','${v}')">${l}</button>`).join('')}</div>`;
  return `<div class="page-h"><div><h2>Sơ đồ phòng</h2><p>${ROOMS.length} phòng · ${roomCount('trong')} trống · ${roomCount('dang_thue')} đang thuê · ${roomCount('da_dat')} đã đặt</p></div>
    <div class="tools">${isOwner()?`<button class="btn sec" onclick="openAddRoom()">${icon('plus','sm')} Thêm phòng</button>`:''}
      <button class="btn" onclick="openNewBook()">${icon('cal','sm')} Tạo đặt phòng</button></div></div>
    <div class="card pad" style="margin-bottom:18px"><div class="flt" style="margin-bottom:0">
      <input class="in" placeholder="Tìm số phòng hoặc tên khách…" value="${esc(RFLT.q)}" oninput="rmFilterLive(this.value)">
      ${seg('floor',[['all','Mọi tầng'],...floors.map(f=>[f,'Tầng '+f])])}
      ${seg('type',[['all','Mọi loại'],['don','Đơn'],['doi','Đôi']])}
      ${seg('status',[['all','Mọi trạng thái'],['trong','Trống'],['dang_thue','Đang thuê'],['da_dat','Đã đặt'],['dang_ve_sinh','Dọn'],['bao_tri','Bảo trì']])}</div>
      <div class="leg" style="margin-top:14px">${['trong','dang_thue','da_dat','dang_ve_sinh','bao_tri'].map(s=>`<span><i class="dot" style="background:${ST_CL[s]}"></i>${ST_LB[s]}</span>`).join('')}</div></div>
    <div id="rmGrid">${rmGridHtml()}</div>`;
}
function openCheckinPick(){
  const free=ROOMS.filter(r=>r.status==='trong'&&!r.needs_cleaning);
  sheet('Chọn phòng để nhận khách',free.length?`<div class="lst">${free.map(r=>`<button class="li" onclick="closeSheet();openCheckin('${r.code}')"><span class="av">${rtag(r.code)}</span><span><span class="tt">${esc(r.code)}</span><span class="ds">${r.room_type==='doi'?'Phòng đôi':'Phòng đơn'} · tầng ${r.floor}</span></span><span class="rt muted">›</span></button>`).join('')}</div>`
    :emptyState('bed','Không còn phòng trống','Tất cả phòng đang có khách, đã đặt hoặc đang dọn.'));
}

/* ---------- chi tiet phong (ngan keo) ---------- */
function setStatus(code,st){
  const r=R(code);
  if((st==='bao_tri'||r.status==='bao_tri')&&!isOwner()) return toast('Chỉ chủ nhà nghỉ đổi được trạng thái bảo trì','err');
  const apply=()=>{ r.status=st; r.needs_cleaning=(st==='dang_ve_sinh'); if(st==='trong')r.note=''; audit('room.status',`${code} → ${ST_LB[st]}`); closeSheet(); render(); toast('Phòng '+code+': '+ST_LB[st]); };
  if(st==='bao_tri') confirmDlg('Đặt phòng '+esc(code)+' vào bảo trì','Phòng sẽ không nhận khách cho tới khi chủ bỏ bảo trì.','Đặt bảo trì',apply,true);
  else apply();
}
function openRoom(code){
  const r=R(code); if(!r) return;
  const s=stayOf(code), c=s?C(s.cust):null, ctr=r.contract?CONTR.find(x=>x.id===r.contract):null, jc=code.replace(/'/g,"\\'");
  const stc=ST_CL[r.status];
  let h=`<div class="row gap" style="margin-bottom:16px;flex-wrap:wrap">
    <span class="ch" style="background:${stc}1f;color:${stc}"><i class="dot" style="background:${stc}"></i>${ST_LB[r.status]}</span>
    <span class="ch">${r.room_type==='doi'?'Phòng đôi':'Phòng đơn'}</span><span class="ch">Tầng ${r.floor}</span><span class="ch">tối đa ${r.max_guests} khách</span>
    ${isOwner()?`<button class="btn ghost sm" style="margin-left:auto" onclick="openRename('${jc}')">${icon('edit','sm')} Đổi tên</button>`:''}</div>`;
  if(r.note) h+=`<div class="note" style="margin-bottom:14px">${esc(r.note)}</div>`;
  if(ctr){
    const cu=C(ctr.cust);
    h+=`<div class="card pad inv" style="margin-bottom:14px"><div class="l"><span class="d">Khách thuê tháng</span><b>${esc(cu.n)}</b></div>
      <div class="l"><span class="d">Hợp đồng</span><b>${ctr.code}</b></div><div class="l"><span class="d">Tiền thuê</span><b>${vnd(ctr.rent)}/tháng</b></div>
      <div class="l"><span class="d">Hết hạn</span><b>${dt(ctr.end)} · ${rel(ctr.end)}</b></div></div>
      <div class="btns"><button class="btn" onclick="go('thue-thang')">Mở hợp đồng</button><button class="btn sec" onclick="viewCustomer(${ctr.cust})">Xem khách</button></div>`;
    return sheet('Phòng '+code,h);
  }
  if(s){
    const pr=calcPrice(code,s.rt,s.in,NOW,s.guests,s.exp), dk=ORD.filter(o=>o.stay===s.id&&o.status==='da_xac_nhan'&&!o.inv).reduce((t,o)=>t+ordTotal(o),0), nd=DECL.filter(d=>d.stay===s.id&&d.status==='chua_khai').length;
    h+=`<div class="card pad inv" style="margin-bottom:14px"><div class="l"><span class="d">Khách</span><b>${esc(c.n)}</b></div>
      <div class="l"><span class="d">Điện thoại</span><b>${esc(c.p||'—')}</b></div><div class="l"><span class="d">Loại thuê</span><b>${RT_LB[s.rt]}</b></div>
      <div class="l"><span class="d">Nhận phòng</span><b>${dtm(s.in)}</b></div><div class="l"><span class="d">Trả dự kiến</span><b>${dtm(s.exp)} · ${rel(s.exp)}</b></div>
      <div class="l"><span class="d">Số người ở</span><b>${s.occ.length} người</b></div>
      ${dk?`<div class="l"><span class="d">Đồ uống chưa ghi hoá đơn</span><b>${vnd(dk)}</b></div>`:''}
      <div class="l tot"><span class="d">Tạm tính đến giờ</span><span>${pr.ok?vnd(pr.sub+dk):'—'}</span></div></div>`;
    if(nd) h+=`<div class="note d" style="margin-bottom:14px"><b>${nd} người chưa khai báo lưu trú.</b> <a href="#" onclick="go('luu-tru');return false">Khai báo ngay ›</a></div>`;
    h+=`<div class="sec">Thao tác nhanh</div><div class="btns" style="margin-bottom:10px"><button class="btn" onclick="openCheckout(${s.id})">${icon('out','sm')} Trả phòng</button>
      <button class="btn sec" onclick="openOrder('${jc}')">${icon('cup','sm')} Thêm đồ uống</button></div>
      <div class="btns" style="margin-bottom:10px"><button class="btn sec" onclick="viewCustomer(${s.cust})">${icon('eye','sm')} Xem khách</button>
      <button class="btn sec" onclick="openExtend(${s.id})">Gia hạn</button><button class="btn sec" onclick="openMove(${s.id})">Đổi phòng</button></div>
      <div class="btns"><button class="btn sec" onclick="openNewBook('${jc}')">${icon('cal','sm')} Tạo đặt phòng</button>
      <button class="btn sec" onclick="openZalo('nhac_tra_phong',${s.cust},${s.id})">Nhắn Zalo</button></div>`;
    return sheet('Phòng '+code,h);
  }
  if(r.status==='bao_tri'){
    h+=`<button class="btn block" ${isOwner()?'':'disabled'} onclick="setStatus('${jc}','trong')">Bỏ bảo trì</button>${isOwner()?'':'<div class="xs muted" style="margin-top:9px">Chỉ chủ nhà nghỉ đổi được trạng thái bảo trì.</div>'}`;
    return sheet('Phòng '+code,h);
  }
  if(r.status==='dang_ve_sinh'){
    h+=`<div class="note" style="margin-bottom:14px">Phòng chưa dọn xong nên chưa cho khách vào.</div><button class="btn block" onclick="setStatus('${jc}','trong')">${icon('check','sm')} Đã dọn xong</button>`;
    return sheet('Phòng '+code,h);
  }
  const b=BOOK.filter(x=>x.room===code&&BK_ACTIVE.includes(x.status)).sort((a,b)=>a.in-b.in)[0];
  if(b) h+=`<div class="note i" style="margin-bottom:14px"><b>Đặt trước:</b> ${esc(C(b.cust).n)} · ${dtm(b.in)} <a href="#" onclick="openBook(${b.id});return false">Xem ›</a></div>`;
  h+=`<div class="sec">Thao tác nhanh</div><button class="btn block" style="margin-bottom:10px" onclick="openCheckin('${jc}')">${icon('key','sm')} Nhận phòng</button>
    <div class="btns" style="margin-bottom:10px"><button class="btn sec" onclick="openNewBook('${jc}')">${icon('cal','sm')} Tạo đặt phòng</button>
    <button class="btn sec" onclick="openOrder('${jc}')">${icon('cup','sm')} Bán đồ uống</button></div>
    <button class="btn sec block" onclick="setStatus('${jc}','bao_tri')">Đặt bảo trì</button>`;
  sheet('Phòng '+code,h);
}
