/* =====================================================================
   NHAN PHONG / DAT PHONG THEO TUNG BUOC + LE TAN + DAT PHONG + POS MINI-BAR
   ===================================================================== */
let WZK='ci';
const WZ_STEPS=['Phòng & loại thuê','Thông tin khách','Thời gian thuê','Chi phí','Cọc & thanh toán','Xác nhận'];
const wzO=()=>WZK==='ci'?CI:NB;
const wzRoom=()=>WZK==='ci'?CI.code:NB.room;
function wzSetRoom(code){ if(WZK==='ci'){CI.code=code;defaultOut();}else{NB.room=code;nbDefaults();} drawWz(); }
function wzSetRt(rt){ const o=wzO(); o.rt=rt; if(WZK==='ci')defaultOut(); else nbDefaults(); drawWz(); }
function wzSet(k,v){ const o=wzO(); o[k]=v; if(WZK==='ci'&&['hours','days'].includes(k))defaultOut();
  if(WZK==='nb'&&k==='date'&&o.rt==='ngay'&&(!o.endDate||o.endDate<=v)) o.endDate=ymd(new Date(+new Date(v+'T00:00:00')+D(1)));
  drawWz(); }
function wzSetEnd(ds,ts){ // gio ket thuc qua dem: nhan vien nhap
  if(!ds||!ts) return; if(WZK==='ci'){ const [y,m,d]=ds.split('-').map(Number), t=toTime(ts); CI.out=new Date(y,m-1,d,t.h,t.m,0,0); }
  else { NB.endDate=ds; NB.endTime=ts; } drawWz(); }
function wzPeriod(){
  if(WZK==='ci') return {tin:new Date(NOW),tout:CI.out};
  return nbRange();
}
function wzPrice(){ const {tin,tout}=wzPeriod(); const o=wzO(); return calcPrice(wzRoom(),o.rt,tin,tout,o.guests,tout); }
function wzValid(n){
  const o=wzO(), {tin,tout}=wzPeriod();
  if(n===1) return !!R(wzRoom());
  if(n===2) return !!(o.cust||(o.newName||'').trim());
  if(n===3){ if(WZK==='nb'){ if(tin<NOW) return false; if(nbConflict(tin,tout)) return false; } return wzPrice().ok; }
  if(n===4) return wzPrice().ok;
  return true;
}
function wzErr(n){
  const o=wzO(), {tin,tout}=wzPeriod();
  if(n===2&&!wzValid(2)) return 'Chọn khách có sẵn hoặc nhập họ tên khách mới.';
  if(n===3&&WZK==='nb'){ if(tin<NOW) return 'Giờ nhận đã qua. Nếu khách đang đến, hãy dùng Nhận phòng.'; const c=nbConflict(tin,tout); if(c) return c+' Hệ thống chặn đặt trùng.'; }
  if(n===3||n===4){ const p=wzPrice(); if(!p.ok) return p.msg+'. Hệ thống chặn cho đến khi có bảng giá hợp lệ.'; }
  return '';
}
function wzNext(){ const o=wzO(); const s=o.step||1; if(!wzValid(s)){ toast(wzErr(s)||'Hoàn thành bước này trước','err'); return; } o.step=Math.min(6,s+1); drawWz(); }
function wzBack(){ const o=wzO(); o.step=Math.max(1,(o.step||1)-1); drawWz(); }
function wzGoStep(n){ const o=wzO(); for(let i=1;i<n;i++) if(!wzValid(i)){ o.step=i; drawWz(); return toast(wzErr(i)||'Hoàn thành bước này trước','err'); } o.step=n; drawWz(); }
function wzLive(){ const b=$('wzNext'); if(b) b.disabled=!wzValid(wzO().step||1); }

function drawWz(){
  const o=wzO(), st=o.step||1, kind=WZK, code=wzRoom(), r=R(code);
  const {tin,tout}=wzPeriod(), pr=wzPrice();
  let body=`<div class="wz">${WZ_STEPS.map((t,i)=>`<button class="s ${i+1===st?'on':i+1<st?'done':''}" onclick="wzGoStep(${i+1})"><span class="n">${i+1<st?'✓':i+1}</span><span class="t">${t}</span></button>`).join('')}</div>`;
  if(st===1){
    const pool=ROOMS.filter(x=>kind==='ci'?(x.status==='trong'&&!x.needs_cleaning||x.code===code):x.status!=='bao_tri');
    body+=`<div class="fld"><label>Chọn phòng</label><div class="grid" style="grid-template-columns:repeat(auto-fill,minmax(112px,1fr));gap:10px">${pool.map(x=>`<button class="rm" style="min-height:0;padding:10px 12px 10px 16px;${x.code===code?'border-color:var(--accent);box-shadow:0 0 0 3px var(--accent-s)':''}" onclick="wzSetRoom('${x.code.replace(/'/g,"\\'")}')"><i class="bar" style="background:${ST_CL[x.status]}"></i><div class="rc" style="font-size:15px">${esc(x.code)}</div><div class="rt">${x.room_type==='doi'?'Đôi':'Đơn'}</div></button>`).join('')}</div>
      ${kind==='ci'&&pool.length===0?emptyState('bed','Không còn phòng trống',''):''}</div>
      <div class="fld"><label>Loại thuê</label><div class="seg">${['gio','dem','ngay','dai_ngay'].map(k=>`<button class="${o.rt===k?'on':''}" onclick="wzSetRt('${k}')">${RT_LB[k]}</button>`).join('')}</div></div>`;
  }
  if(st===2){
    body+=`<div class="twocol"><div class="fld"><label>Khách đứng tên</label><select class="in" onchange="wzSet('cust',this.value)">
        <option value="">— Khách mới —</option>${CUST.filter(c=>!c.sys).map(c=>`<option value="${c.id}" ${o.cust==c.id?'selected':''}>${esc(c.n)} · ${esc(c.p)}</option>`).join('')}</select></div>
      <div class="fld"><label>Số khách trong phòng</label><div class="seg">${[1,2,3,4].map(n=>`<button class="${o.guests===n?'on':''}" onclick="wzSet('guests',${n})">${n}</button>`).join('')}</div>
        ${o.guests>r.max_guests?`<div class="xs" style="color:#9A6710;margin-top:6px">Vượt ${o.guests-r.max_guests} khách so với sức chứa — tự cộng phụ thu.</div>`:''}</div></div>`;
    if(!o.cust) body+=`<div class="twocol"><div class="fld"><label>Họ tên khách mới</label><input class="in" value="${esc(o.newName)}" placeholder="Nguyễn Văn A" oninput="wzO().newName=this.value;wzLive()"></div>
      <div class="fld"><label>Điện thoại</label><input class="in" inputmode="tel" value="${esc(o.newPhone)}" placeholder="09xx xxx xxx" oninput="wzO().newPhone=this.value"></div></div>`;
    body+=`<div class="note i">Ảnh CCCD và giấy tờ được bổ sung ở mục Khách hàng. Sau khi xác nhận, hệ thống tự tạo <b>phiếu khai báo lưu trú cho từng người ở</b>.</div>`;
  }
  if(st===3){
    if(kind==='nb') body+=`<div class="twocol"><div class="fld"><label>Ngày nhận</label><input class="in" type="date" value="${NB.date}" onchange="wzSet('date',this.value||NB.date)"></div>
      <div class="fld"><label>Giờ nhận</label><input class="in" type="time" value="${NB.time}" onchange="wzSet('time',this.value||NB.time)"></div></div>`;
    if(o.rt==='ngay'){ const ed=kind==='ci'?ymd(tout):NB.endDate, et=kind==='ci'?p2(tout.getHours())+':'+p2(tout.getMinutes()):NB.endTime;
      body+=`<div class="twocol"><div class="fld"><label>Ngày kết thúc</label><input class="in" type="date" value="${ed}" onchange="wzSetEnd(this.value,'${et}')"></div>
        <div class="fld"><label>Giờ kết thúc (nhân viên nhập)</label><input class="in" type="time" value="${et}" onchange="wzSetEnd('${ed}',this.value)"></div></div>
        <div class="xs muted" style="margin:-6px 0 14px">Giờ bắt đầu tính là giờ nhận phòng${kind==='ci'?' (bây giờ)':''}. Trả quá giờ kết thúc sẽ bị phụ thu trễ giờ.</div>`; }
    if(o.rt==='gio') body+=`<div class="fld"><label>Dự kiến ở (giờ)</label><div class="seg">${[1,2,3,4,6].map(n=>`<button class="${o.hours===n?'on':''}" onclick="wzSet('hours',${n})">${n} giờ</button>`).join('')}</div></div>`;
    if(o.rt==='ngay'||o.rt==='dai_ngay') body+=`<div class="fld"><label>Số ngày</label><div class="seg">${[1,2,3,5,7].map(n=>`<button class="${o.days===n?'on':''}" onclick="wzSet('days',${n})">${n} ngày</button>`).join('')}</div></div>`;
    body+=`<div class="card pad inv"><div class="l"><span class="d">Nhận phòng</span><b>${kind==='ci'?'Bây giờ · ':''}${dtm(tin)}</b></div><div class="l"><span class="d">Trả phòng dự kiến</span><b>${dtm(tout)}</b></div></div>`;
    const e=wzErr(3); if(e) body+=`<div class="note d" style="margin-top:14px">${esc(e)}</div>`;
  }
  if(st===4){
    body+=pr.ok?`<div class="card pad inv">${pr.items.map(i=>`<div class="l"><span class="d">${esc(i.d)}<span class="q">${i.q} ${i.u} × ${vnd0(i.up)}</span></span><span class="num">${vnd(i.amt)}</span></div>`).join('')}
      <div class="l tot"><span class="d">Tạm tính</span><span class="num">${vnd(pr.sub)}</span></div></div>
      <div class="xs muted" style="margin-top:10px">${esc(pr.dur.label)} · giá tính lại chính xác khi trả phòng; hoá đơn đã chốt dùng bản giá đã đóng băng.</div>`
      :`<div class="note d">${esc(pr.msg)}. Hệ thống <b>chặn</b> cho đến khi có bảng giá hợp lệ.</div>`;
  }
  if(st===5){
    body+=`<div class="twocol"><div class="fld"><label>Tiền cọc (đồng, không bắt buộc)</label><input class="in num" inputmode="numeric" value="${o.dep||''}" placeholder="0" oninput="wzO().dep=Math.max(0,parseInt(this.value.replace(/\\D/g,''))||0)"></div>
      <div class="fld"><label>Hình thức thu cọc</label><div class="seg">${[['tien_mat','Tiền mặt'],['chuyen_khoan','Chuyển khoản'],['qr','Quét QR']].map(([k,l])=>`<button class="${(o.pm||'tien_mat')===k?'on':''}" onclick="wzSet('pm','${k}')">${l}</button>`).join('')}</div></div></div>`;
    if((o.pm||'tien_mat')!=='tien_mat') body+=`<div class="note" style="margin-bottom:14px">${esc(SET.bank_code)} · ${esc(SET.bank_account_number)} · ${esc(SET.bank_account_name)}<br><b>Chỉ xác nhận khi tiền đã về tài khoản.</b></div>`;
    if(kind==='nb') body+=`<div class="fld"><label>Khách đặt qua</label><div class="seg">${[['dien_thoai','Điện thoại'],['zalo','Zalo'],['truc_tiep','Trực tiếp']].map(([k,l])=>`<button class="${NB.src===k?'on':''}" onclick="wzSet('src','${k}')">${l}</button>`).join('')}</div></div>`;
    body+=`<div class="note i">Tiền cọc là <b>khoản nợ phải trả</b>, chưa tính vào doanh thu. Chỉ khi trừ vào hoá đơn lúc trả phòng mới được ghi nhận.</div>`;
  }
  if(st===6){
    const cu=o.cust?C(+o.cust).n:(o.newName||'').trim();
    body+=`<div class="card pad inv"><div class="l"><span class="d">${kind==='ci'?'Nhận phòng':'Đặt phòng'}</span><b>${esc(code)} · ${RT_LB[o.rt]}</b></div>
      <div class="l"><span class="d">Khách</span><b>${esc(cu)} · ${o.guests} người</b></div>
      <div class="l"><span class="d">Thời gian</span><b>${dtm(tin)} → ${dtm(tout)}</b></div>
      <div class="l"><span class="d">Tạm tính</span><b class="num">${pr.ok?vnd(pr.sub):'—'}</b></div>
      <div class="l"><span class="d">Tiền cọc</span><b class="num">${vnd(o.dep||0)}</b></div></div>
      <div class="note i" style="margin-top:14px">${kind==='ci'?'Sau khi xác nhận: phòng chuyển sang <b>Đang thuê</b> và tạo phiếu khai báo lưu trú.':'Sau khi xác nhận: phòng được <b>giữ chỗ</b>; có thể gửi Zalo xác nhận cho khách.'}</div>`;
  }
  const foot=`<button class="btn sec" ${st===1?'style="visibility:hidden"':''} onclick="wzBack()">‹ Quay lại</button>
    <div class="row" style="gap:10px"><button class="btn ghost" onclick="closeDialog()">Huỷ</button>
    ${st<6?`<button class="btn" id="wzNext" ${wzValid(st)?'':'disabled'} onclick="wzNext()">Tiếp tục ›</button>`
          :`<button class="btn" id="wzNext" onclick="wzFinish(this)">${icon('check','sm')} Xác nhận ${kind==='ci'?'nhận phòng':'đặt phòng'}</button>`}</div>`;
  dialog((kind==='ci'?'Nhận phòng ':'Đặt phòng ')+(code||''),body,foot);
}
function drawCheckin(){ WZK='ci'; drawWz(); }
function drawNewBook(){ WZK='nb'; drawWz(); }
function wzFinish(btn){
  withLoading(btn,()=>{
    if(WZK==='ci'){
      const n=STAYS.length, cn=CUST.length; doCheckin();
      if(STAYS.length>n){ const s=STAYS[STAYS.length-1];
        if(CI.dep>0) DEPOS.push({cust:s.cust,amt:CI.dep,status:'dang_giu',booking:null,pm:CI.pm||'tien_mat'});
        if(CI.fromBook){ const b=BOOK.find(x=>x.id===CI.fromBook); if(b){ b.status='da_nhan_phong'; } }
        audit('stay.checkin',`${s.room} · ${C(s.cust).n}`); }
    }else doNewBook();
  },500);
}
function startCheckinFromBook(id){
  const b=BOOK.find(x=>x.id===id); if(!b) return;
  const r=R(b.room); if(r.status==='dang_thue') return toast('Phòng '+b.room+' đang có khách — chưa nhận được','err');
  closeSheet(); openCheckin(b.room); CI.cust=String(b.cust); CI.guests=b.guests; CI.rt=b.rt==='thang'?'ngay':b.rt; CI.fromBook=b.id; defaultOut(); CI.step=3; drawCheckin();
}

/* ---------- le tan: nhan/tra phong ---------- */
function vFrontDesk(){
  const arr=BOOK.filter(b=>BK_ACTIVE.includes(b.status)&&sameDay(b.in,NOW)).sort((a,b)=>a.in-b.in);
  const inh=STAYS.filter(s=>!s.out).sort((a,b)=>a.exp-b.exp);
  const tb=(cols,rows,empty)=>rows.length?`<div class="tbw"><table class="dt"><thead><tr>${cols.map((c,i)=>`<th class="${i===cols.length-1?'r':''}">${c}</th>`).join('')}</tr></thead><tbody>${rows.join('')}</tbody></table></div>`:`<div class="card">${empty}</div>`;
  let h=`<div class="page-h"><div><h2>Nhận / Trả phòng</h2><p>${arr.length} khách đến hôm nay · ${inh.length} khách đang lưu trú</p></div>
    <div class="tools"><button class="btn" onclick="openCheckinPick()">${icon('key','sm')} Nhận phòng mới</button><button class="btn sec" onclick="openNewBook()">${icon('cal','sm')} Đặt phòng</button></div></div>
    <div class="sec">Khách đến hôm nay</div>`;
  h+=tb(['Phòng','Khách','Giờ đến','Loại thuê','Cọc',''],arr.map(b=>`<tr><td class="nm">${esc(b.room)}</td><td>${esc(C(b.cust).n)}</td><td>${hm(b.in)}</td><td>${RT_LB[b.rt]}</td><td class="num">${b.dep?vnd(b.dep):'—'}</td>
      <td class="r"><button class="btn sm" onclick="startCheckinFromBook(${b.id})">Nhận phòng</button></td></tr>`),emptyState('cal','Hôm nay chưa có khách đặt trước','Khách vãng lai: bấm “Nhận phòng mới”.'));
  h+=`<div class="sec">Đang lưu trú</div>`;
  h+=tb(['Phòng','Khách','Nhận','Trả dự kiến','Tạm tính',''],inh.map(s=>{
    const pr=calcPrice(s.room,s.rt,s.in,NOW,s.guests,s.exp), dk=ORD.filter(o=>o.stay===s.id&&o.status==='da_xac_nhan'&&!o.inv).reduce((t,o)=>t+ordTotal(o),0), late=s.exp<NOW;
    return `<tr><td class="nm">${esc(s.room)}</td><td>${esc(C(s.cust).n)}<div class="xs muted">${s.occ.length} người · ${RT_LB[s.rt]}</div></td><td>${dtm(s.in)}</td>
      <td>${dtm(s.exp)} <span class="ch ${late?'r':sameDay(s.exp,NOW)?'y':'n'}">${late?'quá giờ':rel(s.exp)}</span></td><td class="num">${pr.ok?vnd(pr.sub+dk):'—'}</td>
      <td class="r"><button class="btn sm sec" onclick="openOrder('${s.room.replace(/'/g,"\\'")}')">+ Đồ uống</button> <button class="btn sm" onclick="openCheckout(${s.id})">Trả phòng</button></td></tr>`;}),emptyState('bed','Chưa có khách lưu trú',''));
  return h;
}

/* ---------- dat phong ---------- */
let BKF='sap';
function vBookings(){
  const all=BOOK.slice().sort((a,b)=>a.in-b.in), list=BKF==='sap'?all.filter(b=>BK_ACTIVE.includes(b.status)):BKF==='huy'?all.filter(b=>['da_huy','khong_den'].includes(b.status)):all;
  const days=[...Array(14)].map((_,i)=>{const d=new Date(NOW);d.setHours(0,0,0,0);return new Date(+d+D(i));});
  const cell=(r,d)=>{ const a=+d,z=+d+D(1); const s=STAYS.find(x=>x.room===r.code&&+x.in<z&&+(x.out||x.exp)>a); const b=BOOK.find(x=>x.room===r.code&&BK_ACTIVE.includes(x.status)&&+x.in<z&&+x.out>a);
    const c=r.contract&&CONTR.find(x=>x.id===r.contract&&+x.start<z&&+x.end>a);
    const col=c?'#9DBEE6':s?'#3978C6':b?'#E6A23C':''; const tip=c?'Thuê tháng':s?'Đang ở: '+C(s.cust).n:b?'Đặt: '+C(b.cust).n:'Trống';
    return `<td style="padding:3px"><div title="${esc(tip)}" style="height:22px;border-radius:5px;background:${col||'#F1F5F9'}"></div></td>`; };
  return `<div class="page-h"><div><h2>Đặt phòng</h2><p>${all.filter(b=>BK_ACTIVE.includes(b.status)).length} đặt trước đang hiệu lực</p></div>
    <div class="tools"><button class="btn" onclick="openNewBook()">${icon('plus','sm')} Tạo đặt phòng mới</button></div></div>
    <div class="flt"><div class="seg">${[['sap','Sắp tới'],['all','Tất cả'],['huy','Đã huỷ / không đến']].map(([k,l])=>`<button class="${BKF===k?'on':''}" onclick="BKF='${k}';render()">${l}</button>`).join('')}</div></div>
    ${list.length?`<div class="tbw"><table class="dt"><thead><tr><th>Mã</th><th>Khách</th><th>Phòng</th><th>Nhận</th><th>Trả</th><th>Cọc</th><th>Nguồn</th><th class="r">Trạng thái</th></tr></thead><tbody>${list.map(b=>`<tr class="cl" onclick="openBook(${b.id})"><td class="nm">DP-${b.id}</td><td>${esc(C(b.cust).n)}</td><td>${esc(b.room)}</td><td>${dtm(b.in)}</td><td>${dtm(b.out)}</td><td class="num">${b.dep?vnd(b.dep):'—'}</td><td>${b.src==='zalo'?'Zalo':b.src==='dien_thoai'?'Điện thoại':'Trực tiếp'}</td><td class="r"><span class="ch ${BK_CH[b.status]}">${BK_LB[b.status]}</span></td></tr>`).join('')}</tbody></table></div>`
      :`<div class="card">${emptyState('cal','Chưa có đặt phòng','Bấm “Tạo đặt phòng mới” để thêm.')}</div>`}
    <div class="sec">Lịch phòng 14 ngày tới</div>
    <div class="tbw" style="padding:10px"><table style="width:100%;border-collapse:collapse;font-size:12px"><thead><tr><th style="text-align:left;padding:4px 8px;position:sticky;left:0;background:#fff">Phòng</th>${days.map(d=>`<th style="font-weight:500;color:var(--tx2);padding:4px 0;min-width:34px">${p2(d.getDate())}/${p2(d.getMonth()+1)}</th>`).join('')}</tr></thead>
      <tbody>${ROOMS.map(r=>`<tr><td style="padding:3px 8px;font-weight:600;position:sticky;left:0;background:#fff;white-space:nowrap">${esc(r.code)}</td>${days.map(d=>cell(r,d)).join('')}</tr>`).join('')}</tbody></table>
      <div class="legend" style="margin-top:12px;padding-left:8px"><span><i style="background:#3978C6"></i>Đang ở</span><span><i style="background:#E6A23C"></i>Đã đặt</span><span><i style="background:#9DBEE6"></i>Thuê tháng</span><span><i style="background:#F1F5F9;border:1px solid #E5EAF1"></i>Trống</span></div></div>`;
}

/* ---------- POS do uong ---------- */
let POS={tab:'pos',cat:'all',q:''};
function openOrder(code){
  const s=stayOf(code);
  OD={code,stay:s?s.id:null,items:{},settle:s?'ghi_vao_hoa_don':'tra_ngay'};
  POS.tab='pos'; closeSheet(); VIEW='mini-bar'; render();
}
function openOrderPick(){ POS.tab='pos'; closeSheet(); VIEW='mini-bar'; render(); }
function drawOrder(){ if(VIEW==='mini-bar'&&POS.tab==='pos'&&$('posCart')) posRefresh(); else render(); }
function posEnsure(){ if(!OD||!OD.items) OD={code:'',stay:null,items:{},settle:'tra_ngay'}; }
function posRoom(code){ const s=code?stayOf(code):null; OD.code=code; OD.stay=s?s.id:null; OD.settle=s?'ghi_vao_hoa_don':'tra_ngay'; posRefresh(true); }
function posGridHtml(){
  const q=POS.q.trim().toLowerCase();
  const list=PROD.filter(p=>p.act&&(POS.cat==='all'||p.cat===POS.cat)&&(!q||p.n.toLowerCase().includes(q)));
  if(!list.length) return emptyState('cup','Không có sản phẩm','Thử đổi nhóm hoặc từ khoá.');
  return `<div class="grid" style="grid-template-columns:repeat(auto-fill,minmax(150px,1fr));gap:12px">${list.map(p=>{
    const q=OD.items[p.id]||0, out=p.stock<=0, low=p.stock<=p.min&&!out;
    return `<button class="rm" style="padding:0;min-height:0;${out?'opacity:.5;pointer-events:none':''}${q?'border-color:var(--accent);box-shadow:0 0 0 3px var(--accent-s)':''}" onclick="setQ(${p.id},1)">
      <div style="height:96px;background:#F8FAFC;display:flex;align-items:center;justify-content:center;font-size:36px">${p.img?`<img src="${p.img}" alt="" style="width:100%;height:100%;object-fit:contain;background:#fff">`:(CAT_IC[p.cat]||'📦')}</div>
      ${q?`<span class="flag" style="left:8px;right:auto;top:8px;bottom:auto;background:var(--accent)">${q}</span>`:''}
      <div style="padding:10px 12px 12px"><div style="font-weight:600;font-size:13px;line-height:1.3;min-height:34px">${esc(p.n)}</div>
        <div class="row sp" style="margin-top:6px"><b class="num" style="font-size:14px;color:${p.sell?'var(--tx)':'var(--bad)'}">${p.sell?vnd(p.sell):'Chưa có giá'}</b>
        <span class="ch ${out?'r':low?'y':'n'}" style="padding:2px 8px">${out?'Hết':low?'Sắp hết '+p.stock:'Còn '+p.stock}</span></div></div></button>`;}).join('')}</div>`;
}
function posCartHtml(){
  const ids=Object.keys(OD.items), tot=ids.reduce((t,id)=>t+P(+id).sell*OD.items[id],0), anyZero=ids.some(id=>!P(+id).sell);
  const s=OD.stay?S(OD.stay):null, c=s?C(s.cust):null;
  const rooms=ROOMS.filter(r=>r.status!=='bao_tri');
  return `<div class="fld"><label>Phòng</label><select class="in" onchange="posRoom(this.value)"><option value="">— Chọn phòng —</option>
      ${rooms.map(r=>{const st=stayOf(r.code);return `<option value="${esc(r.code)}" ${OD.code===r.code?'selected':''}>${esc(r.code)}${st?' · '+esc(C(st.cust).n):' · không có khách'}</option>`;}).join('')}</select></div>
    ${s?`<div class="card pad inv" style="margin-bottom:14px;background:#F8FAFC;box-shadow:none"><div class="l"><span class="d">Khách đang ở</span><b>${esc(c.n)}</b></div><div class="l" style="border:0"><span class="d">Nhận phòng</span><b>${dtm(s.in)}</b></div></div>`
      :OD.code?`<div class="note" style="margin-bottom:14px">Phòng không có khách lưu trú — chỉ bán và thu tiền ngay.</div>`:''}
    <div style="max-height:300px;overflow:auto;margin-bottom:12px">${ids.length?ids.map(id=>{const p=P(+id),q=OD.items[id];return `<div class="row sp" style="padding:9px 0;border-bottom:1px dashed var(--border)">
      <div style="min-width:0"><div style="font-weight:600;font-size:13px">${esc(p.n)}</div><div class="xs muted num">${vnd0(p.sell)} đ × ${q}</div></div>
      <div class="row" style="gap:6px"><button class="x" style="border:1px solid var(--border)" onclick="setQ(${p.id},-1)">−</button><b class="num" style="min-width:22px;text-align:center">${q}</b><button class="x" style="border:1px solid var(--border)" onclick="setQ(${p.id},1)">+</button></div>
      <b class="num" style="min-width:84px;text-align:right">${vnd(p.sell*q)}</b></div>`;}).join(''):emptyState('cup','Chưa chọn món','Bấm vào sản phẩm bên trái để thêm.')}</div>
    <div class="inv"><div class="l tot" style="margin-top:0"><span class="d">Tổng cộng</span><span class="num">${vnd(tot)}</span></div></div>
    <div class="fld" style="margin-top:14px"><label>Thanh toán</label><div class="seg">
      <button class="${OD.settle==='ghi_vao_hoa_don'?'on':''}" ${OD.stay?'':'disabled style="opacity:.45"'} onclick="OD.settle='ghi_vao_hoa_don';posRefresh()">Ghi vào hoá đơn phòng</button>
      <button class="${OD.settle==='tra_ngay'?'on':''}" onclick="OD.settle='tra_ngay';posRefresh()">Thu tiền ngay</button></div></div>
    <button class="btn block" id="posOk" ${ids.length&&OD.code&&!anyZero?'':'disabled'} onclick="posConfirm(this)">${ids.length?(OD.settle==='tra_ngay'?'Thu '+vnd(tot):'Ghi '+vnd(tot)+' vào phòng '+esc(OD.code)):'Chọn đồ uống'}</button>
    <button class="btn ghost block" style="margin-top:8px" ${ids.length?'':'disabled'} onclick="OD.items={};posRefresh()">Xoá giỏ</button>
    <div class="xs muted" style="text-align:center;margin-top:10px">Tồn kho chỉ bị trừ khi xác nhận. Giá bán lưu theo thời điểm bán.</div>`;
}
function posRefresh(full){ if($('posGrid')) $('posGrid').innerHTML=posGridHtml(); if($('posCart')) $('posCart').innerHTML=posCartHtml(); }
function posConfirm(btn){ withLoading(btn,()=>{ doOrder(); OD.items={}; render(); },450); }
function posSearch(v){ POS.q=v; $('posGrid').innerHTML=posGridHtml(); }
function vMinibar(){
  posEnsure();
  const own=isOwner(), rev=ORD.filter(o=>o.status==='da_xac_nhan').reduce((t,o)=>t+ordTotal(o),0);
  let h=`<div class="page-h"><div><h2>Đồ uống & Mini-bar</h2><p>${PROD.filter(p=>p.act).length} mặt hàng đang bán · ${lowStock().length} sắp hết</p></div>
    <div class="tools"><div class="seg" style="min-width:300px">${[['pos','Bán hàng'],['kho','Danh mục & tồn kho']].map(([k,l])=>`<button class="${POS.tab===k?'on':''}" onclick="POS.tab='${k}';render()">${l}</button>`).join('')}</div></div></div>`;
  if(POS.tab==='pos'){
    const cats=['all',...new Set(PROD.filter(p=>p.act).map(p=>p.cat))];
    h+=`<div style="display:grid;grid-template-columns:minmax(0,1fr) 380px;gap:18px;align-items:start">
      <div><div class="flt"><input class="in" style="flex:1;max-width:320px" placeholder="Tìm sản phẩm…" value="${esc(POS.q)}" oninput="posSearch(this.value)">
        <div class="row" style="gap:8px;flex-wrap:wrap">${cats.map(c=>`<button class="chip ${POS.cat===c?'on':''}" onclick="POS.cat='${c}';render()">${c==='all'?'Tất cả':(CAT_IC[c]||'')+' '+CAT_LB[c]}</button>`).join('')}</div></div>
        <div id="posGrid">${posGridHtml()}</div></div>
      <div class="card pad" style="position:sticky;top:0"><h3 style="margin-bottom:14px">Đơn hàng</h3><div id="posCart">${posCartHtml()}</div></div></div>`;
  }else{
    h+=`<div class="tiles" style="margin-bottom:18px"><div class="tile"><div class="lb">Giá trị tồn kho</div><div class="vl sm num">${vnd(PROD.reduce((t,p)=>t+p.stock*p.buy,0))}</div></div>
      <div class="tile ${lowStock().length?'bad':''}"><div class="lb">Sắp hết hàng</div><div class="vl num">${lowStock().length}</div></div>
      ${own?`<div class="tile"><div class="lb">Doanh thu đồ uống (đơn đã xác nhận)</div><div class="vl sm num">${vnd(rev)}</div></div>`:''}</div>
      <div class="tools" style="margin-bottom:14px;justify-content:flex-end">${own?`<button class="btn" onclick="openProduct(null)">${icon('plus','sm')} Thêm mặt hàng</button>`:''}</div>
      <div class="tbw"><table class="dt"><thead><tr><th></th><th>Tên</th><th>Nhóm</th><th class="r">Giá bán</th>${own?'<th class="r">Giá nhập</th><th class="r">Lãi</th>':''}<th class="r">Tồn</th><th>Trạng thái</th><th class="r"></th></tr></thead><tbody>
      ${PROD.map(p=>`<tr style="${p.act?'':'opacity:.55'}"><td style="width:60px">${pimg(p)}</td><td class="nm">${esc(p.n)}</td><td>${CAT_LB[p.cat]}</td><td class="r num">${vnd(p.sell)}</td>
        ${own?`<td class="r num">${vnd(p.buy)}</td><td class="r num">${p.sell>p.buy?Math.round((p.sell-p.buy)/p.sell*100)+'%':'—'}</td>`:''}
        <td class="r num"><b style="${p.stock<=p.min&&p.act?'color:var(--bad)':''}">${p.stock}</b> <span class="muted xs">/ min ${p.min}</span></td>
        <td>${!p.act?'<span class="ch n">ngừng bán</span>':p.stock<=p.min?'<span class="ch r">sắp hết</span>':'<span class="ch g">đủ hàng</span>'}</td>
        <td class="r"><button class="btn sm sec" onclick="openStock(${p.id})">Nhập kho</button>${own?` <button class="btn sm sec" onclick="openProduct(${p.id})">Sửa</button>`:''}</td></tr>`).join('')}</tbody></table></div>
      ${own?'<div class="xs muted" style="margin-top:10px">Sửa giá bán chỉ áp dụng cho đơn mới; đơn cũ giữ giá tại thời điểm bán.</div>':''}`;
  }
  return h;
}
