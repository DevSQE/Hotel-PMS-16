/* =====================================================================
   KHACH HANG + KHAI BAO LUU TRU + BANG GIA + NGUOI DUNG + CAI DAT
   ===================================================================== */
DECL.forEach(d=>{ if(!d.by) d.by='Lê Thị B'; });
const USERS=[
  {id:1,name:'Nguyễn Văn A',user:'chu.nhanghi',role:'owner',active:true,canId:true,last:new Date(NOW-H(1))},
  {id:2,name:'Lê Thị B',user:'letan1',role:'staff',active:true,canId:true,last:new Date(NOW-H(3))},
  {id:3,name:'Trần Văn C',user:'letan2',role:'staff',active:true,canId:false,last:new Date(NOW-D(2))}
];
const canViewId=()=>isOwner()||(USERS.find(u=>u.role==='staff'&&u.id===2)||{}).canId;
function readImg(file,max,cb){
  if(!file) return; if(!/^image\//.test(file.type)) return toast('Chọn file ảnh (JPG, PNG)','err');
  const rd=new FileReader(); rd.onload=()=>{ const im=new Image(); im.onload=()=>{ const k=Math.min(1,max/Math.max(im.width,im.height)), c=document.createElement('canvas');
    c.width=Math.round(im.width*k); c.height=Math.round(im.height*k); const g=c.getContext('2d'); g.fillStyle='#fff'; g.fillRect(0,0,c.width,c.height); g.drawImage(im,0,0,c.width,c.height); cb(c.toDataURL('image/jpeg',.8)); };
    im.onerror=()=>toast('Không đọc được ảnh','err'); im.src=rd.result; }; rd.readAsDataURL(file);
}

/* ---------- khach hang ---------- */
let CUSEL=null, CQ2='', REVID={};
function viewCustomer(id){ CUSEL=id; closeSheet(); VIEW='khach-hang'; render(); }
function openCust(id){ viewCustomer(id); }
function custList(){ const q=CQ2.toLowerCase().trim();
  return CUST.filter(c=>!c.sys&&(!q||c.n.toLowerCase().includes(q)||(c.p||'').replace(/\s/g,'').includes(q.replace(/\s/g,''))||(canViewId()&&(c.cccd||'').includes(q))||(c.pp||'').toLowerCase().includes(q))); }
function custListHtml(){ const l=custList();
  return l.length?l.map(c=>{const inh=STAYS.some(s=>!s.out&&(s.cust===c.id||s.occ.includes(c.id)));
    return `<button class="li" style="${CUSEL===c.id?'background:var(--accent-s)':''}" onclick="CUSEL=${c.id};render()"><span class="av">${initials(c.n)}</span><span style="flex:1;min-width:0"><span class="tt">${esc(c.n)}</span><span class="ds">${esc(c.p||'—')} · ${c.cat==='viet_nam'?'Việt Nam':esc(c.nat||'Nước ngoài')}</span></span>${inh?'<span class="ch g">đang ở</span>':''}</button>`;}).join('')
    :emptyState('users','Không tìm thấy khách','Thử tên hoặc số điện thoại khác.'); }
function custSearch(v){ CQ2=v; $('cuList').innerHTML=custListHtml(); }
function vCustomers(){
  const list=custList(); if(CUSEL===null||!C(CUSEL)||C(CUSEL).sys) CUSEL=(list[0]||{}).id||null;
  return `<div class="page-h"><div><h2>Khách hàng</h2><p>${CUST.filter(c=>!c.sys).length} hồ sơ khách</p></div><div class="tools"><button class="btn" onclick="openCustForm(null)">${icon('plus','sm')} Thêm khách</button></div></div>
    <div style="display:grid;grid-template-columns:340px minmax(0,1fr);gap:18px;align-items:start">
      <div><input class="in" style="margin-bottom:12px" placeholder="Tìm tên, SĐT${canViewId()?', CCCD':''}…" value="${esc(CQ2)}" oninput="custSearch(this.value)"><div class="lst" id="cuList" style="max-height:calc(100vh - 260px);overflow:auto">${custListHtml()}</div></div>
      <div>${CUSEL?custProfile(C(CUSEL)):`<div class="card">${emptyState('users','Chưa chọn khách','')}</div>`}</div></div>`;
}
function custProfile(c){
  const inc=s=>s.cust===c.id||(s.occ||[]).includes(c.id), stays=STAYS.filter(inc).sort((a,b)=>b.in-a.in), invs=INV.filter(i=>i.cust===c.id).sort((a,b)=>b.id-a.id), decs=DECL.filter(d=>d.cust===c.id).sort((a,b)=>b.id-a.id);
  const idn=c.cat==='viet_nam'?c.cccd:c.pp, show=REVID[c.id]&&canViewId();
  const row=(k,v)=>`<div class="l"><span class="d">${k}</span><b style="text-align:right;max-width:62%">${v||'<span class="muted" style="font-weight:400">—</span>'}</b></div>`;
  const imgBox=(side,label)=>c['img'+side]?`<button class="rm" style="min-height:0;padding:0" onclick="viewIdImg(${c.id},'${side}')"><div style="height:90px;background:#F8FAFC;display:flex;align-items:center;justify-content:center;color:var(--tx3)">${icon('lock')}</div><div style="padding:8px 10px;font-size:12.5px;font-weight:600">${label}<div class="xs muted" style="font-weight:400">Bấm để xem (có ghi nhật ký)</div></div></button>`
    :`<label class="rm" style="min-height:0;padding:0;cursor:pointer;display:block"><div style="height:90px;background:#F8FAFC;display:flex;align-items:center;justify-content:center;color:var(--tx3)">${icon('plus')}</div><div style="padding:8px 10px;font-size:12.5px;font-weight:600">${label}<div class="xs muted" style="font-weight:400">Chưa có — tải ảnh</div></div><input type="file" accept="image/*" style="display:none" onchange="uploadId(${c.id},'${side}',this)"></label>`;
  return `<div class="card pad" style="margin-bottom:18px"><div class="row sp"><div class="row" style="gap:14px"><span class="av" style="width:54px;height:54px;font-size:18px;border-radius:14px">${initials(c.n)}</span>
      <div><h3 style="font-size:18px">${esc(c.n)}</h3><div class="muted small">${c.cat==='viet_nam'?'Công dân Việt Nam':'Người nước ngoài · '+esc(c.nat||'')} · ${stays.length} lượt ở</div></div></div>
      <div class="tools"><button class="btn sec sm" onclick="openCustForm(${c.id})">${icon('edit','sm')} Sửa</button><button class="btn sec sm" onclick="openZalo('nhac_tra_phong',${c.id},null)">Nhắn Zalo</button></div></div></div>
    <div class="g2" style="margin-bottom:18px">
      <div class="card pad"><h3 style="margin-bottom:6px">Thông tin cá nhân</h3><div class="inv">${row('Họ và tên',esc(c.n))}${row('Ngày sinh',c.dob?dt(new Date(c.dob)):'')}${row('Giới tính',c.g==='nam'?'Nam':c.g==='nu'?'Nữ':'')}${row('Địa chỉ',esc(c.addr))}</div></div>
      <div class="card pad"><h3 style="margin-bottom:6px">Liên hệ</h3><div class="inv">${row('Điện thoại',esc(c.p))}${row('Phân loại',c.cat==='viet_nam'?'Công dân Việt Nam':'Người nước ngoài')}${c.cat!=='viet_nam'?row('Quốc tịch',esc(c.nat)):''}</div></div></div>
    <div class="card pad" style="margin-bottom:18px"><div class="row sp" style="margin-bottom:8px"><h3>Giấy tờ tùy thân</h3>${canViewId()?'':'<span class="ch n">không có quyền xem</span>'}</div>
      <div class="inv">${row(c.cat==='viet_nam'?'Số CCCD':'Số hộ chiếu',canViewId()?(idn?(show?esc(idn):mask(idn))+` <button class="btn ghost sm" onclick="revealId(${c.id})">${show?'Ẩn':'Hiện số'}</button>`:''):'<span class="muted">Bị ẩn</span>')}</div>
      ${c.cat==='viet_nam'?(canViewId()?`<div class="g2" style="margin-top:14px;gap:12px">${imgBox('F','CCCD mặt trước')}${imgBox('B','CCCD mặt sau')}</div>
        <div class="xs muted" style="margin-top:10px">Ảnh lưu trong bucket riêng tư, chỉ xem qua liên kết có thời hạn và <b>không nằm trong file backup</b>. Mỗi lần xem được ghi nhật ký.</div>`:`<div class="note" style="margin-top:12px">Bạn chưa được cấp quyền xem giấy tờ. Hãy nhờ chủ nhà nghỉ.</div>`)
        :`<div class="note" style="margin-top:12px">Người nước ngoài: chỉ nhập số hộ chiếu để khai báo, <b>không lưu ảnh hộ chiếu</b>.</div>`}</div>
    <div class="card" style="margin-bottom:18px"><div class="card-h"><h3>Lịch sử lưu trú</h3></div><div style="padding:8px 4px 4px">${stays.length?`<table class="dt"><thead><tr><th>Phòng</th><th>Nhận</th><th>Trả</th><th>Loại thuê</th></tr></thead><tbody>${stays.map(s=>`<tr><td class="nm">${esc(s.room)}</td><td>${dtm(s.in)}</td><td>${s.out?dtm(s.out):'<span class="ch g">đang ở</span>'}</td><td>${RT_LB[s.rt]}</td></tr>`).join('')}</tbody></table>`:emptyState('bed','Chưa có lượt ở','')}</div></div>
    <div class="g2"><div class="card"><div class="card-h"><h3>Lịch sử thanh toán</h3></div><div style="padding:8px 4px 4px">${invs.length?`<table class="dt"><thead><tr><th>Hoá đơn</th><th>Ngày</th><th class="r">Giá trị</th></tr></thead><tbody>${invs.map(i=>`<tr class="cl" onclick="openInvoice(${i.id})"><td class="nm">HD-${i.id}</td><td>${dt(i.day)}</td><td class="r num">${vnd(i.total)}</td></tr>`).join('')}</tbody></table>`:emptyState('receipt','Chưa có hoá đơn','')}</div></div>
      <div class="card"><div class="card-h"><h3>Lịch sử khai báo lưu trú</h3></div><div style="padding:8px 4px 4px">${decs.length?`<table class="dt"><thead><tr><th>Phòng</th><th>Loại</th><th>Trạng thái</th></tr></thead><tbody>${decs.map(d=>`<tr class="cl" onclick="openDecl(${d.id})"><td class="nm">${esc(d.room)}</td><td>${d.type==='luu_tru'?'Lưu trú':'Tạm trú'}</td><td><span class="ch ${DS_CH[d.status]}">${DS_LB[d.status]}</span></td></tr>`).join('')}</tbody></table>`:emptyState('shield','Chưa có khai báo','')}</div></div></div>`;
}
function revealId(id){ if(!canViewId()) return; REVID[id]=!REVID[id]; if(REVID[id]) audit('identity.view',`Xem số giấy tờ: ${C(id).n}`); render(); }
function uploadId(id,side,inp){ readImg(inp.files[0],900,d=>{ C(id)['img'+side]=d; C(id).doc=true; audit('identity.upload',`${C(id).n} · mặt ${side==='F'?'trước':'sau'}`); render(); toast('Đã lưu ảnh (bucket riêng tư)'); }); }
function viewIdImg(id,side){ if(!canViewId()) return toast('Bạn không có quyền xem giấy tờ','err'); audit('identity.view',`Xem ảnh CCCD ${side==='F'?'mặt trước':'mặt sau'}: ${C(id).n}`);
  dialog('Ảnh CCCD · '+C(id).n,`<div class="note" style="margin-bottom:14px">Truy cập riêng tư — liên kết hết hạn sau vài phút. Không gửi ảnh này qua Zalo.</div><img src="${C(id)['img'+side]}" alt="" style="max-width:100%;border-radius:10px;border:1px solid var(--border)">`); }
let CF2={};
function openCustForm(id){
  const c=id?C(id):null; CF2=c?{id,n:c.n,p:c.p||'',cat:c.cat,dob:c.dob||'',g:c.g||'',addr:c.addr||'',cccd:c.cccd||'',pp:c.pp||'',nat:c.nat||''}:{id:null,n:'',p:'',cat:'viet_nam',dob:'',g:'',addr:'',cccd:'',pp:'',nat:''}; drawCustForm();
}
function custErrs(){ const e={}, f=CF2;
  if(!f.n.trim()) e.n='Nhập họ tên'; if(f.p&&!/^[+\d][\d\s.\-]{7,}$/.test(f.p.trim())) e.p='Số điện thoại không hợp lệ';
  if(f.cat==='viet_nam'&&f.cccd&&!/^\d{12}$/.test(f.cccd.replace(/\s/g,''))) e.cccd='CCCD gồm đúng 12 số';
  if(f.cat!=='viet_nam'&&f.pp&&!/^[A-Za-z0-9]{6,12}$/.test(f.pp.trim())) e.pp='Số hộ chiếu 6–12 ký tự chữ/số';
  return e; }
function drawCustForm(){
  const f=CF2, e=custErrs(), er=k=>e[k]?`<div class="ferr">${e[k]}</div>`:'';
  dialog(f.id?'Sửa hồ sơ khách':'Thêm khách mới',`<div class="twocol"><div class="fld"><label>Họ và tên *</label><input class="in ${e.n?'err':''}" value="${esc(f.n)}" oninput="CF2.n=this.value;cfLive()">${er('n')}</div>
    <div class="fld"><label>Điện thoại</label><input class="in ${e.p?'err':''}" value="${esc(f.p)}" oninput="CF2.p=this.value;cfLive()">${er('p')}</div>
    <div class="fld"><label>Phân loại</label><div class="seg"><button class="${f.cat==='viet_nam'?'on':''}" onclick="CF2.cat='viet_nam';drawCustForm()">Việt Nam</button><button class="${f.cat!=='viet_nam'?'on':''}" onclick="CF2.cat='nuoc_ngoai';drawCustForm()">Nước ngoài</button></div></div>
    <div class="fld"><label>Giới tính</label><div class="seg"><button class="${f.g==='nam'?'on':''}" onclick="CF2.g='nam';drawCustForm()">Nam</button><button class="${f.g==='nu'?'on':''}" onclick="CF2.g='nu';drawCustForm()">Nữ</button></div></div>
    <div class="fld"><label>Ngày sinh</label><input class="in" type="date" value="${esc(f.dob)}" onchange="CF2.dob=this.value"></div>
    ${f.cat==='viet_nam'?`<div class="fld"><label>Số CCCD (12 số)</label><input class="in ${e.cccd?'err':''}" inputmode="numeric" value="${esc(f.cccd)}" oninput="CF2.cccd=this.value;cfLive()">${er('cccd')}</div>`
      :`<div class="fld"><label>Số hộ chiếu</label><input class="in ${e.pp?'err':''}" value="${esc(f.pp)}" oninput="CF2.pp=this.value;cfLive()">${er('pp')}</div>`}</div>
    ${f.cat!=='viet_nam'?`<div class="fld"><label>Quốc tịch</label><input class="in" value="${esc(f.nat)}" oninput="CF2.nat=this.value"></div>`:''}
    <div class="fld"><label>Địa chỉ thường trú</label><input class="in" value="${esc(f.addr)}" oninput="CF2.addr=this.value"></div>`,
    `<button class="btn sec" onclick="closeDialog()">Huỷ</button><button class="btn" id="cfOk" ${Object.keys(e).length?'disabled':''} onclick="saveCust()">Lưu hồ sơ</button>`);
}
function cfLive(){ const b=$('cfOk'); if(b) b.disabled=!!Object.keys(custErrs()).length; }
function saveCust(){ const f=CF2; if(Object.keys(custErrs()).length) return toast('Kiểm tra lại thông tin','err');
  let c; if(f.id){ c=C(f.id); } else { c={id:Math.max(...CUST.map(x=>x.id))+1,doc:false}; CUST.push(c); }
  Object.assign(c,{n:f.n.trim(),p:f.p.trim(),cat:f.cat,dob:f.dob,g:f.g,addr:f.addr.trim(),cccd:f.cat==='viet_nam'?f.cccd.replace(/\s/g,''):'',pp:f.cat!=='viet_nam'?f.pp.trim():'',nat:f.cat!=='viet_nam'?f.nat.trim():''});
  audit(f.id?'customer.update':'customer.create',c.n); CUSEL=c.id; closeDialog(); render(); toast('Đã lưu hồ sơ '+c.n); }

/* ---------- khai bao luu tru ---------- */
let DFF='open';
function vResidence(){
  const all=declOpen().sort((a,b)=>(a.status==='chua_khai'?0:1)-(b.status==='chua_khai'?0:1)||a.deadline-b.deadline);
  const list=DFF==='open'?all.filter(d=>d.status!=='da_xac_nhan'&&d.status!=='khong_ap_dung'):all, n=k=>all.filter(d=>d.status===k).length;
  const dl=d=>{ if(d.status!=='chua_khai') return `<span class="muted">${d.ref||'—'}</span>`; const ms=d.deadline-NOW;
    return ms<0?`<span class="ch r">quá hạn ${rel(d.deadline).replace('quá ','')}</span>`:ms<H(3)?`<span class="ch y">còn ${rel(d.deadline).replace('còn ','')}</span>`:`<span class="muted">hạn ${hm(d.deadline)} ${p2(d.deadline.getDate())}/${p2(d.deadline.getMonth()+1)}</span>`; };
  return `<div class="page-h"><div><h2>Khai báo lưu trú</h2><p>Chuẩn bị dữ liệu, theo dõi hạn chót và lưu mã xác nhận</p></div><div class="tools">${portalBtn('Mở cổng Công an chính thức','')}</div></div>
    <div class="tiles" style="margin-bottom:18px"><div class="tile ${n('chua_khai')?'bad':''}"><div class="lb">Chưa khai</div><div class="vl num">${n('chua_khai')}</div>${declOver().length?`<div class="sub" style="color:var(--bad)">${declOver().length} quá hạn</div>`:''}</div>
      <div class="tile"><div class="lb">Chờ xác nhận</div><div class="vl num">${n('cho_xac_nhan')}</div></div><div class="tile"><div class="lb">Đã xác nhận</div><div class="vl num">${n('da_xac_nhan')}</div></div><div class="tile"><div class="lb">Tổng cần khai</div><div class="vl num">${all.length}</div></div></div>
    <div class="note i" style="margin-bottom:18px">Ứng dụng <b>không tự gửi</b> dữ liệu lên cổng Công an. Nó chuẩn bị sẵn thông tin, theo dõi hạn chót và lưu mã xác nhận; nhân viên tự nhập trên cổng chính thức.</div>
    <div class="flt"><div class="seg">${[['open','Cần xử lý'],['all','Tất cả khách đang ở']].map(([k,l])=>`<button class="${DFF===k?'on':''}" onclick="DFF='${k}';render()">${l}</button>`).join('')}</div></div>
    ${list.length?`<div class="tbw"><table class="dt"><thead><tr><th>Khách</th><th>Phòng</th><th>Loại</th><th>Hạn chót / Mã xác nhận</th><th>Trạng thái</th><th>Người phụ trách</th><th class="r"></th></tr></thead><tbody>${list.map(d=>{const c=C(d.cust), ok=declComplete(d);
      return `<tr class="cl" onclick="openDecl(${d.id})"><td class="nm">${esc(c.n)}${ok?'':'<div class="xs" style="color:#9A6710;font-weight:500">thiếu thông tin</div>'}</td><td>${esc(d.room)}</td><td>${d.cat==='viet_nam'?'Thông báo lưu trú':'Khai báo tạm trú · '+esc(c.nat||'')}</td><td>${dl(d)}</td><td><span class="ch ${DS_CH[d.status]}">${DS_LB[d.status]}</span></td><td>${esc(d.by||'—')}</td>
        <td class="r"><button class="btn sm sec" onclick="event.stopPropagation();openDecl(${d.id})">Cập nhật</button></td></tr>`;}).join('')}</tbody></table></div>`
      :`<div class="card">${emptyState('shield','Không có khai báo cần xử lý','Khi có khách mới nhận phòng, phiếu khai báo sẽ xuất hiện ở đây.')}</div>`}
    <div class="sec">Hạn chót đang áp dụng</div><div class="card pad inv" style="max-width:640px"><div class="l"><span class="d">Công dân Việt Nam</span><b>trước ${SET.deadline_vn_cutoff_time}</b></div>
      <div class="l"><span class="d">Đến sau ${SET.deadline_vn_cutoff_time}</span><b>trước ${SET.deadline_vn_next_morning} hôm sau</b></div><div class="l"><span class="d">Người nước ngoài</span><b>trong ${SET.deadline_foreign_hours} giờ</b></div></div>
    <div class="xs muted" style="margin-top:10px;max-width:720px">Theo Thông tư 116/2026/TT-BCA (hiệu lực 01/7/2026); Nghị định 347/2026/NĐ-CP: phạt 2–12 triệu đồng tuỳ số người không được thông báo. Hạn chót nằm trong Cài đặt, không viết cứng.</div>`;
}

/* ---------- tach legacy settings thanh cac muc ---------- */
function legacySections(){
  const html=vSettingsLegacy(), parts=html.split('<div class="sec">').slice(1), map={};
  parts.forEach(p=>{ const i=p.indexOf('</div>'), title=p.slice(0,i); let body=p.slice(i+6);
    const open=(body.match(/<div[\s>]/g)||[]).length, close=(body.match(/<\/div>/g)||[]).length;
    if(close>open) body=body.replace(/\s*<\/div>\s*$/,''); map[title]=body; });
  return map;
}
const secCard=(t,b)=>`<div class="sec" style="margin-top:0">${t}</div>${b}`;

/* ---------- bang gia ---------- */
function vPricing(){
  const s=legacySections();
  return `<div class="page-h"><div><h2>Bảng giá</h2><p>Giá theo loại phòng và hình thức thuê — sửa là có hiệu lực cho lần tính tiền sau</p></div></div>
    <div style="max-width:760px">${secCard('Giá phòng',s['Bảng giá']||'')}
    <div class="sec">Hạn mức giảm giá của nhân viên</div>${s['Hạn mức giảm giá của nhân viên']||''}</div>`;
}

/* ---------- nguoi dung ---------- */
function vUsers(){
  const act=USERS.filter(u=>u.active).length, st=USERS.filter(u=>u.role==='staff').length;
  return `<div class="page-h"><div><h2>Quản lý người dùng</h2><p>${act} tài khoản đang hoạt động · tối đa 1 chủ và 2 nhân viên</p></div>
    <div class="tools"><button class="btn" ${st>=2?'disabled':''} onclick="openUserForm()">${icon('plus','sm')} Thêm nhân viên</button></div></div>
    <div class="tbw"><table class="dt"><thead><tr><th>Họ tên</th><th>Tên đăng nhập</th><th>Vai trò</th><th>Xem giấy tờ (CCCD)</th><th>Đăng nhập gần nhất</th><th>Trạng thái</th><th class="r"></th></tr></thead><tbody>
    ${USERS.map(u=>`<tr><td class="nm">${esc(u.name)}</td><td>${esc(u.user)}</td><td><span class="ch ${u.role==='owner'?'b':''}">${u.role==='owner'?'Chủ (Admin)':'Nhân viên'}</span></td>
      <td>${u.role==='owner'?'<span class="muted">Luôn có</span>':`<label class="row" style="gap:8px"><input type="checkbox" ${u.canId?'checked':''} onchange="toggleUserId(${u.id},this.checked)"> ${u.canId?'Được xem':'Không'}</label>`}</td>
      <td>${dtm(u.last)}</td><td><span class="ch ${u.active?'g':'n'}">${u.active?'Hoạt động':'Đã khoá'}</span></td>
      <td class="r">${u.role==='owner'?'':`<button class="btn sm sec" onclick="resetPw(${u.id})">Đặt lại mật khẩu</button> <button class="btn sm ${u.active?'sec':''}" onclick="toggleUser(${u.id})">${u.active?'Khoá':'Mở khoá'}</button>`}</td></tr>`).join('')}</tbody></table></div>
    <div class="sec">Quyền theo vai trò</div>${permTable()}`;
}
function permTable(){
  const rows=[['Xem sơ đồ phòng, nhận/trả phòng, đặt phòng',1,1],['Bán đồ uống, ghi chi phí',1,1],['Ghi nhận thanh toán',1,1],['Giảm giá hoá đơn','Không giới hạn','Trong hạn mức'],['Hoàn tiền / điều chỉnh hoá đơn',1,0],['Xem doanh thu, báo cáo, lãi/lỗ',1,0],['Sửa bảng giá, danh mục đồ uống, thông tin nhà nghỉ',1,0],['Xem ảnh & số giấy tờ khách',1,'Theo quyền cấp'],['Quản lý người dùng, sao lưu, đổi địa chỉ cổng Công an',1,0]];
  const c=v=>v===1?'<span class="ch g">Có</span>':v===0?'<span class="ch n">Không</span>':`<span class="ch y">${v}</span>`;
  return `<div class="tbw"><table class="dt"><thead><tr><th>Quyền</th><th>Chủ</th><th>Nhân viên</th></tr></thead><tbody>${rows.map(r=>`<tr><td>${r[0]}</td><td>${c(r[1])}</td><td>${c(r[2])}</td></tr>`).join('')}</tbody></table></div>`;
}
function toggleUserId(id,v){ const u=USERS.find(x=>x.id===id); u.canId=v; audit('user.permission',`${u.name}: xem giấy tờ = ${v?'có':'không'}`); render(); toast('Đã cập nhật quyền'); }
function toggleUser(id){ const u=USERS.find(x=>x.id===id); const go2=()=>{ u.active=!u.active; audit('user.active',`${u.name}: ${u.active?'mở khoá':'khoá'}`); render(); toast(u.active?'Đã mở khoá':'Đã khoá tài khoản'); };
  if(u.active) confirmDlg('Khoá tài khoản',`${esc(u.name)} sẽ không đăng nhập được cho tới khi bạn mở khoá. Dữ liệu cũ giữ nguyên.`,'Khoá',go2,true); else go2(); }
function resetPw(id){ const u=USERS.find(x=>x.id===id), pw='MH'+Math.random().toString(36).slice(2,8).toUpperCase();
  confirmDlg('Đặt lại mật khẩu',`Tạo mật khẩu tạm cho <b>${esc(u.name)}</b>?`,'Tạo mật khẩu',()=>{ audit('user.reset_password',u.name); dialog('Mật khẩu tạm',`<div class="note i" style="margin-bottom:12px">Chỉ hiện một lần. Nhân viên nên đổi ngay khi đăng nhập.</div><div style="font-size:24px;font-weight:700;letter-spacing:.08em;text-align:center;padding:18px;background:var(--bg);border-radius:10px" class="num">${pw}</div>`,`<span></span><button class="btn" onclick="closeDialog()">Đã ghi lại</button>`,{sm:true}); }); }
let UFM={};
function openUserForm(){ UFM={name:'',user:''}; drawUserForm(); }
function userErr(){ const e={}; if(!UFM.name.trim()) e.name='Nhập họ tên'; if(!/^[a-z0-9._]{4,20}$/.test(UFM.user)) e.user='4–20 ký tự: chữ thường, số, dấu . _'; else if(USERS.some(u=>u.user===UFM.user)) e.user='Tên đăng nhập đã tồn tại'; return e; }
function drawUserForm(){ const e=userErr(), er=k=>UFM[k]!==undefined&&UFM[k]!==''&&e[k]?`<div class="ferr">${e[k]}</div>`:'';
  dialog('Thêm nhân viên',`<div class="fld"><label>Họ tên</label><input class="in" value="${esc(UFM.name)}" oninput="UFM.name=this.value;ufLive()"></div>
    <div class="fld"><label>Tên đăng nhập</label><input class="in" value="${esc(UFM.user)}" oninput="UFM.user=this.value.toLowerCase();ufLive()"><div class="ferr" id="ufE">${er('user')}</div></div>
    <div class="note i">Hệ thống tạo mật khẩu tạm; nhân viên mới <b>không</b> được xem ảnh giấy tờ cho tới khi bạn cấp quyền.</div>`,
    `<button class="btn sec" onclick="closeDialog()">Huỷ</button><button class="btn" id="ufOk" ${Object.keys(e).length?'disabled':''} onclick="saveUser()">Tạo tài khoản</button>`,{sm:true}); }
function ufLive(){ const e=userErr(); $('ufOk').disabled=!!Object.keys(e).length; $('ufE').textContent=(UFM.user&&e.user)||''; }
function saveUser(){ if(Object.keys(userErr()).length||USERS.filter(u=>u.role==='staff').length>=2) return toast('Không tạo được tài khoản','err');
  USERS.push({id:Math.max(...USERS.map(u=>u.id))+1,name:UFM.name.trim(),user:UFM.user,role:'staff',active:true,canId:false,last:new Date(0)}); audit('user.create',UFM.user); closeDialog(); render(); toast('Đã tạo tài khoản '+UFM.user); }

/* ---------- cai dat theo danh muc ---------- */
let SETC='chung';
const SETCATS=[['chung','Cài đặt chung','home'],['phong','Phòng','bed'],['gia','Quy tắc giá','tag'],['sanpham','Sản phẩm đồ uống','cup'],['kho','Tồn kho','box'],['taikhoan','Tài khoản','usercog'],['quyen','Phân quyền','lock'],['khaibao','Khai báo lưu trú','shield'],['cong','Cổng Công an chính thức','alert'],['zalo','Mẫu tin Zalo','file'],['backup','Sao lưu & phục hồi','down'],['update','Cập nhật ứng dụng','trend']];
function vSettings(){
  const s=legacySections(); let body='';
  if(SETC==='chung') body=(s['Thông tin nhà nghỉ']||'');
  else if(SETC==='phong') body=`<div class="row sp" style="margin-bottom:14px"><div class="sec" style="margin:0">Danh sách phòng</div><button class="btn" onclick="openAddRoom()">${icon('plus','sm')} Thêm phòng</button></div>
    <div class="tbw"><table class="dt"><thead><tr><th>Phòng</th><th>Tầng</th><th>Loại</th><th>Tối đa</th><th>Trạng thái</th><th class="r"></th></tr></thead><tbody>${ROOMS.map(r=>`<tr><td class="nm">${esc(r.code)}</td><td>${r.floor}</td><td>${r.room_type==='doi'?'Đôi':'Đơn'}</td><td>${r.max_guests} khách</td><td><span class="ch" style="background:${ST_CL[r.status]}1f;color:${ST_CL[r.status]}">${ST_LB[r.status]}</span></td><td class="r"><button class="btn sm sec" onclick="openRename('${r.code.replace(/'/g,"\\'")}')">Đổi tên</button></td></tr>`).join('')}</tbody></table></div>`;
  else if(SETC==='gia') body=`<div class="note i" style="margin-bottom:16px">Bảng giá chi tiết nằm ở mục <b>Bảng giá</b>. Mỗi lần sửa tạo một version mới; hoá đơn đã chốt dùng bản giá đã đóng băng.</div><button class="btn" style="margin-bottom:18px" onclick="go('bang-gia')">Mở Bảng giá</button><div class="sec">Hạn mức giảm giá của nhân viên</div>${s['Hạn mức giảm giá của nhân viên']||''}`;
  else if(SETC==='sanpham') body=`<div class="note i" style="margin-bottom:16px">Quản lý giá bán, giá nhập, ảnh và trạng thái bán ở mục Đồ uống & Mini-bar.</div><button class="btn" onclick="POS.tab='kho';go('mini-bar')">Mở danh mục đồ uống</button>`;
  else if(SETC==='kho') body=`<div class="sec" style="margin-top:0">Mức tồn kho tối thiểu</div><div class="tbw"><table class="dt"><thead><tr><th>Sản phẩm</th><th class="r">Tồn</th><th class="r">Tối thiểu</th><th>Tình trạng</th></tr></thead><tbody>${PROD.filter(p=>p.act).map(p=>`<tr><td class="nm">${esc(p.n)}</td><td class="r num">${p.stock}</td><td class="r num">${p.min}</td><td>${p.stock<=p.min?'<span class="ch r">sắp hết</span>':'<span class="ch g">đủ</span>'}</td></tr>`).join('')}</tbody></table></div><button class="btn sec" style="margin-top:14px" onclick="POS.tab='kho';go('mini-bar')">Nhập kho / sửa mức tối thiểu</button>`;
  else if(SETC==='taikhoan') body=`<div class="note i" style="margin-bottom:16px">Tạo, khoá tài khoản và đặt lại mật khẩu ở mục Người dùng.</div><button class="btn" onclick="go('nguoi-dung')">Mở Quản lý người dùng</button>`;
  else if(SETC==='quyen') body=permTable();
  else if(SETC==='khaibao') body=secCard('Hạn chót khai báo lưu trú',s['Hạn chót khai báo lưu trú']||'');
  else if(SETC==='cong') body=secCard('Khai báo lưu trú',s['Khai báo lưu trú']||'');
  else if(SETC==='zalo') body=s['Mẫu tin Zalo']||'';
  else if(SETC==='backup') body=secCard('Dung lượng & sao lưu',s['Dung lượng & sao lưu']||'');
  else if(SETC==='update') body=`<div class="card pad inv" style="max-width:560px"><div class="l"><span class="d">Phiên bản hiện tại</span><b>${APP_VERSION}</b></div><div class="l"><span class="d">Kênh cập nhật</span><b>Ổn định</b></div><div class="l"><span class="d">Lần kiểm tra gần nhất</span><b>${dt(NOW)} ${hm(NOW)}</b></div></div>
    <button class="btn" style="margin-top:16px" onclick="checkUpdate(this)">Kiểm tra cập nhật</button><div class="xs muted" style="margin-top:10px;max-width:560px">Bản cài đặt Windows kiểm tra bản mới từ kho phát hành và chỉ cài khi bạn đồng ý. Dữ liệu nằm trên Supabase nên cập nhật ứng dụng không ảnh hưởng dữ liệu.</div>`;
  return `<div class="page-h"><div><h2>Cài đặt</h2><p>Chỉ chủ nhà nghỉ truy cập được</p></div></div>
    <div style="display:grid;grid-template-columns:240px minmax(0,1fr);gap:22px;align-items:start"><div class="lst" style="padding:6px">${SETCATS.map(([k,l,ic])=>`<button class="li" style="border:0;border-radius:9px;padding:10px 12px;${SETC===k?'background:var(--accent-s);color:var(--accent-d);font-weight:600':''}" onclick="SETC='${k}';render()">${icon(ic,'sm')}<span>${l}</span></button>`).join('')}</div>
      <div style="max-width:760px">${body}</div></div>`;
}
function checkUpdate(btn){ withLoading(btn,()=>toast('Bạn đang dùng bản mới nhất ('+APP_VERSION+')'),900); }
