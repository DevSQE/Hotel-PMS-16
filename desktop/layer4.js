/* =====================================================================
   HOA DON (A4) + THANH TOAN + THU CHI + XUAT CSV
   ===================================================================== */
function downloadCSV(name,rows){
  const csv='﻿'+rows.map(r=>r.map(c=>{c=String(c??'');return /[",\n;]/.test(c)?'"'+c.replace(/"/g,'""')+'"':c;}).join(',')).join('\r\n');
  if(!BROWSER){ return csv; }
  const a=document.createElement('a'); a.href=URL.createObjectURL(new Blob([csv],{type:'text/csv;charset=utf-8'})); a.download=name; document.body.appendChild(a); a.click();
  setTimeout(()=>{URL.revokeObjectURL(a.href);a.remove();},500); toast('Đã xuất '+name); return csv;
}
const invCust=i=>i.cust?C(i.cust):null;
const invOut=i=>i.total-i.paid;
const invSt=i=>invOut(i)<=0?['g','Đã thanh toán']:i.paid>0?['y','Thanh toán một phần']:['r','Chưa thanh toán'];
const PM_LB={tien_mat:'Tiền mặt',chuyen_khoan:'Chuyển khoản',qr:'Quét QR',hoan:'Hoàn tiền'};
let HDF='all', HDP='30', HDQ='';
function vInvoices(){
  const lim=HDP==='all'?0:+NOW-D(+HDP), q=HDQ.trim().toLowerCase();
  const list=INV.filter(i=>(!lim||+i.day>=lim)&&(HDF==='all'||(HDF==='no'?invOut(i)>0:invOut(i)<=0))&&(!q||('hd-'+i.id).includes(q)||(invCust(i)&&invCust(i).n.toLowerCase().includes(q))||(i.room||'').toLowerCase().includes(q))).sort((a,b)=>b.id-a.id);
  const sum=(f)=>list.reduce((t,i)=>t+f(i),0), own=isOwner();
  return `<div class="page-h"><div><h2>Hoá đơn & Thanh toán</h2><p>${list.length} hoá đơn trong bộ lọc</p></div>
    <div class="tools">${own?`<button class="btn sec" onclick="exportInvoices()">${icon('down','sm')} Xuất CSV</button>`:''}</div></div>
    <div class="tiles" style="margin-bottom:18px"><div class="tile"><div class="lb">Tổng giá trị hoá đơn</div><div class="vl sm num">${vnd(sum(i=>i.total))}</div></div>
      <div class="tile"><div class="lb">Đã thu</div><div class="vl sm num">${vnd(sum(i=>i.paid))}</div></div>
      <div class="tile ${sum(invOut)>0?'bad':''}"><div class="lb">Còn phải thu</div><div class="vl sm num">${vnd(sum(invOut))}</div><div class="sub">${list.filter(i=>invOut(i)>0).length} hoá đơn</div></div></div>
    <div class="flt"><input class="in" placeholder="Tìm mã HD, khách, phòng…" value="${esc(HDQ)}" oninput="HDQ=this.value;invLive()">
      <div class="seg">${[['all','Tất cả'],['no','Còn nợ'],['paid','Đã thanh toán']].map(([k,l])=>`<button class="${HDF===k?'on':''}" onclick="HDF='${k}';render()">${l}</button>`).join('')}</div>
      <div class="seg">${[['7','7 ngày'],['30','30 ngày'],['all','Tất cả']].map(([k,l])=>`<button class="${HDP===k?'on':''}" onclick="HDP='${k}';render()">${l}</button>`).join('')}</div></div>
    <div id="invTbl">${invTable(list)}</div>`;
}
function invTable(list){
  return list.length?`<div class="tbw"><table class="dt"><thead><tr><th>Mã</th><th>Ngày</th><th>Phòng</th><th>Khách</th><th class="r">Giá trị</th><th class="r">Đã thu</th><th class="r">Còn nợ</th><th>Trạng thái</th></tr></thead><tbody>
    ${list.slice(0,80).map(i=>{const s=invSt(i),c=invCust(i);return `<tr class="cl" onclick="openInvoice(${i.id})"><td class="nm">HD-${i.id}</td><td>${dt(i.day)}</td><td>${esc(i.room||'—')}</td><td>${c?esc(c.n):'<span class="muted">Khách lẻ</span>'}</td><td class="r num">${vnd(i.total)}</td><td class="r num">${vnd(i.paid)}</td><td class="r num" style="${invOut(i)>0?'color:var(--bad);font-weight:600':''}">${invOut(i)>0?vnd(invOut(i)):'—'}</td><td><span class="ch ${s[0]}">${s[1]}</span></td></tr>`;}).join('')}</tbody></table></div>`
    :`<div class="card">${emptyState('receipt','Không có hoá đơn','Thử đổi bộ lọc.')}</div>`;
}
function invLive(){ const lim=HDP==='all'?0:+NOW-D(+HDP), q=HDQ.trim().toLowerCase();
  $('invTbl').innerHTML=invTable(INV.filter(i=>(!lim||+i.day>=lim)&&(HDF==='all'||(HDF==='no'?invOut(i)>0:invOut(i)<=0))&&(!q||('hd-'+i.id).includes(q)||(invCust(i)&&invCust(i).n.toLowerCase().includes(q))||(i.room||'').toLowerCase().includes(q))).sort((a,b)=>b.id-a.id)); }
function exportInvoices(){ if(!isOwner()) return toast('Chỉ chủ xuất được dữ liệu','err');
  downloadCSV('hoa-don.csv',[['Mã','Ngày','Phòng','Khách','Tiền phòng','Đồ uống','Giảm giá','Cọc trừ','Phải thanh toán','Đã thu','Còn nợ']].concat(INV.map(i=>['HD-'+i.id,dt(i.day),i.room||'',invCust(i)?invCust(i).n:'Khách lẻ',invRoom(i),invDrink(i),i.disc,i.dep||0,i.total,i.paid,invOut(i)]))); }

function openInvoice(id){
  const i=INV.find(x=>x.id===id); if(!i) return;
  const c=invCust(i), pays=PAY.filter(p=>p.inv===id), st=invSt(i), own=isOwner();
  const body=`<div class="a4" id="a4">
    <div class="hh"><div><b style="font-size:16px">${esc(SET.hotel_name)}</b><div>${esc(SET.hotel_address)}</div><div>ĐT: ${esc(SET.hotel_phone)}</div></div>
      <div style="text-align:right"><b>HĐ: HD-${i.id}</b><div>Ngày: ${dt(i.day)} ${hm(i.day)}</div></div></div>
    <h2>HOÁ ĐƠN DỊCH VỤ LƯU TRÚ</h2><div style="text-align:center;color:#64748B;margin-bottom:14px">${st[1]}</div>
    <table><tr><th style="width:22%">Khách hàng</th><td>${c?esc(c.n):'Khách lẻ'}${c&&c.p?' · '+esc(c.p):''}</td><th style="width:16%">Phòng</th><td>${esc(i.room||'—')} · ${i.tp==='doi'?'đôi':'đơn'}</td></tr>
      <tr><th>Thời gian ở</th><td>${i.in?dtm(i.in)+' → '+dtm(i.out||i.day):dt(i.day)}</td><th>Loại thuê</th><td>${RT_LB[i.rt]||'—'}</td></tr></table>
    <table><thead><tr><th>Khoản mục</th><th class="rr" style="width:30%">Thành tiền</th></tr></thead><tbody>
      <tr><td>Tiền phòng</td><td class="rr">${vnd(invRoom(i))}</td></tr><tr><td>Đồ uống / mini-bar</td><td class="rr">${vnd(invDrink(i))}</td></tr>
      <tr><td>Dịch vụ khác</td><td class="rr">${vnd(0)}</td></tr>
      <tr class="tt"><td>Cộng trước giảm giá</td><td class="rr">${vnd(i.sub)}</td></tr>
      ${i.disc?`<tr><td>Giảm giá${i.reason?' — '+esc(i.reason):''}</td><td class="rr">−${vnd0(i.disc)} đ</td></tr>`:''}
      ${i.dep?`<tr><td>Trừ tiền cọc đã nhận</td><td class="rr">−${vnd0(i.dep)} đ</td></tr>`:''}
      <tr class="tt"><td>Số tiền phải thanh toán</td><td class="rr">${vnd(i.total)}</td></tr></tbody></table>
    <table><thead><tr><th>Thanh toán đã nhận</th><th>Hình thức</th><th class="rr">Số tiền</th></tr></thead><tbody>
      ${pays.length?pays.map(p=>`<tr><td>${dt(p.day)} ${hm(p.day)}${p.note?' · '+esc(p.note):''}</td><td>${PM_LB[p.pm]||'Tiền mặt'}</td><td class="rr">${p.amt<0?'−':''}${vnd0(p.amt)} đ</td></tr>`).join(''):'<tr><td colspan="3" style="color:#64748B">Chưa có thanh toán</td></tr>'}
      <tr class="tt"><td colspan="2">Còn phải thu</td><td class="rr">${vnd(Math.max(invOut(i),0))}</td></tr></tbody></table>
    ${i.note?`<p style="margin-top:12px"><b>Ghi chú:</b> ${esc(i.note)}</p>`:''}
    <div style="display:flex;justify-content:space-between;margin-top:36px;text-align:center"><div style="width:40%">Khách hàng<br><span style="color:#64748B">(ký, ghi rõ họ tên)</span></div><div style="width:40%">Người lập hoá đơn<br><span style="color:#64748B">(ký, ghi rõ họ tên)</span></div></div></div>
    <div class="noprint" style="margin-top:18px"><div class="fld"><label>Ghi chú nội bộ (lưu cùng hoá đơn)</label><input class="in" id="invNote" value="${esc(i.note||'')}" placeholder="VD: khách hẹn trả nốt ngày mai"></div></div>`;
  const foot=`<div class="row" style="gap:8px;flex-wrap:wrap"><button class="btn sec" onclick="saveInvNote(${id})">Lưu</button>
      <button class="btn sec" onclick="printInv()">${icon('printer','sm')} In</button><button class="btn sec" onclick="printInv(true)">${icon('down','sm')} Xuất PDF</button></div>
    <div class="row" style="gap:8px">${own&&i.paid>0?`<button class="btn sec" onclick="refundInv(${id})">Hoàn tiền / điều chỉnh</button>`:''}
      <button class="btn" ${invOut(i)>0?'':'disabled'} onclick="payInv(${id})">Ghi nhận thanh toán</button></div>`;
  dialog('Hoá đơn HD-'+id,body,foot);
}
function saveInvNote(id){ const i=INV.find(x=>x.id===id), v=($('invNote').value||'').trim(); i.note=v; audit('invoice.note',`HD-${id}`); toast('Đã lưu hoá đơn HD-'+id); openInvoice(id); }
function printInv(pdf){
  if(!BROWSER||typeof window.print!=='function') return toast('In được khi chạy trong ứng dụng/trình duyệt');
  if(pdf) toast('Trong hộp thoại in, chọn “Lưu dạng PDF”');
  document.body.classList.add('printing'); setTimeout(()=>{ window.print(); setTimeout(()=>document.body.classList.remove('printing'),400); },pdf?600:50);
}
let PYF={};
function payInv(id){
  const i=INV.find(x=>x.id===id); PYF={id,amt:invOut(i),pm:'tien_mat',note:''}; drawPay();
}
function drawPay(){
  const i=INV.find(x=>x.id===PYF.id), out=invOut(i), bad=PYF.amt<=0?'Nhập số tiền lớn hơn 0':PYF.amt>out?'Không được vượt số còn nợ ('+vnd(out)+')':'';
  dialog('Ghi nhận thanh toán · HD-'+i.id,`<div class="card pad inv" style="margin-bottom:16px;box-shadow:none"><div class="l"><span class="d">Còn phải thu</span><b>${vnd(out)}</b></div></div>
    <div class="fld"><label>Số tiền nhận (đồng)</label><input class="in num ${bad?'err':''}" inputmode="numeric" value="${PYF.amt||''}" oninput="PYF.amt=parseInt(this.value.replace(/\\D/g,''))||0;payLive()"><div class="ferr" id="pyE">${bad}</div></div>
    <div class="fld"><label>Hình thức</label><div class="seg">${[['tien_mat','Tiền mặt'],['chuyen_khoan','Chuyển khoản'],['qr','Quét QR']].map(([k,l])=>`<button class="${PYF.pm===k?'on':''}" onclick="PYF.pm='${k}';drawPay()">${l}</button>`).join('')}</div></div>
    ${PYF.pm!=='tien_mat'?`<div class="note">${esc(SET.bank_code)} · ${esc(SET.bank_account_number)} · ${esc(SET.bank_account_name)}<br><b>Chỉ xác nhận khi tiền đã về tài khoản.</b> Hệ thống không tự biết khách đã chuyển.</div>`:''}`,
    `<button class="btn sec" onclick="openInvoice(${i.id})">‹ Quay lại</button><button class="btn" id="pyOk" ${bad?'disabled':''} onclick="doPay(this)">Xác nhận đã nhận tiền</button>`);
}
function payLive(){ const i=INV.find(x=>x.id===PYF.id), out=invOut(i), bad=PYF.amt<=0?'Nhập số tiền lớn hơn 0':PYF.amt>out?'Không được vượt số còn nợ ('+vnd(out)+')':'';
  $('pyE').textContent=bad; $('pyOk').disabled=!!bad; }
function doPay(btn){ withLoading(btn,()=>{ const i=INV.find(x=>x.id===PYF.id); if(PYF.amt<=0||PYF.amt>invOut(i)) return toast('Số tiền không hợp lệ','err');
  PAY.push({inv:i.id,amt:PYF.amt,day:new Date(NOW),pm:PYF.pm}); i.paid+=PYF.amt; audit('payment.in',`HD-${i.id} · ${vnd(PYF.amt)} · ${PM_LB[PYF.pm]}`);
  render(); openInvoice(i.id); toast('Đã ghi nhận '+vnd(PYF.amt)); },400); }
function refundInv(id){
  if(!isOwner()) return toast('Chỉ chủ được hoàn tiền / điều chỉnh','err');
  PYF={id,amt:0,pm:'tien_mat',note:''}; drawRefund();
}
function drawRefund(){
  const i=INV.find(x=>x.id===PYF.id), bad=PYF.amt<=0?'Nhập số tiền hoàn':PYF.amt>i.paid?'Không hoàn quá số đã thu ('+vnd(i.paid)+')':!PYF.note.trim()?'Bắt buộc ghi lý do':'';
  dialog('Hoàn tiền / điều chỉnh · HD-'+i.id,`<div class="note" style="margin-bottom:16px">Giao dịch thanh toán không bao giờ bị sửa hay xoá. Hoàn tiền tạo <b>một dòng âm</b> riêng và ghi nhật ký.</div>
    <div class="fld"><label>Số tiền hoàn (tối đa ${vnd(i.paid)})</label><input class="in num" inputmode="numeric" value="${PYF.amt||''}" oninput="PYF.amt=parseInt(this.value.replace(/\\D/g,''))||0;rfLive()"></div>
    <div class="fld"><label>Lý do (bắt buộc)</label><input class="in" value="${esc(PYF.note)}" oninput="PYF.note=this.value;rfLive()"></div><div class="ferr" id="rfE">${bad}</div>`,
    `<button class="btn sec" onclick="openInvoice(${i.id})">‹ Quay lại</button><button class="btn dgr" id="rfOk" ${bad?'disabled':''} onclick="doRefund()">Xác nhận hoàn tiền</button>`);
}
function rfLive(){ const i=INV.find(x=>x.id===PYF.id), bad=PYF.amt<=0?'Nhập số tiền hoàn':PYF.amt>i.paid?'Không hoàn quá số đã thu':!PYF.note.trim()?'Bắt buộc ghi lý do':''; $('rfE').textContent=bad; $('rfOk').disabled=!!bad; }
function doRefund(){ if(!isOwner()) return; const i=INV.find(x=>x.id===PYF.id);
  if(PYF.amt<=0||PYF.amt>i.paid||!PYF.note.trim()) return toast('Thông tin hoàn tiền chưa hợp lệ','err');
  PAY.push({inv:i.id,amt:-PYF.amt,day:new Date(NOW),pm:'hoan',note:PYF.note.trim()}); i.paid-=PYF.amt; audit('payment.refund',`HD-${i.id} · ${vnd(PYF.amt)} · ${PYF.note.trim()}`);
  render(); openInvoice(i.id); toast('Đã hoàn '+vnd(PYF.amt)); }

/* ---------- thu chi ---------- */
let FP='month', FC='all';
function finRange(){ const t0=new Date(NOW); t0.setHours(0,0,0,0);
  return FP==='today'?+t0:FP==='7'?+t0-D(6):FP==='30'?+t0-D(29):+new Date(NOW.getFullYear(),NOW.getMonth(),1); }
function finData(){ const a=finRange();
  const inv=INV.filter(i=>+i.day>=a), pay=PAY.filter(p=>+p.day>=a), exp=EXP.filter(e=>+e.day>=a&&(FC==='all'||e.cat===FC));
  const room=inv.reduce((t,i)=>t+invRoom(i),0), drink=inv.reduce((t,i)=>t+invDrink(i),0), disc=inv.reduce((t,i)=>t+i.disc,0);
  const cash=pay.reduce((t,p)=>t+p.amt,0), ex=exp.reduce((t,e)=>t+e.amt,0);
  return {inv,pay,exp,room,drink,disc,other:0,rec:room+drink-disc,cash,ex,net:cash-ex}; }
function vFinance(){
  const own=isOwner(), d=finData(), todayExp=EXP.filter(e=>sameDay(e.day,NOW));
  const grp=(t,rows,note)=>`<div class="card pad"><h3 style="margin-bottom:6px">${t}</h3><div class="inv">${rows.map(r=>`<div class="l ${r[2]||''}"><span class="d">${r[0]}</span><b class="num">${r[1]}</b></div>`).join('')}</div>${note?`<div class="xs muted" style="margin-top:10px">${note}</div>`:''}</div>`;
  let h=`<div class="page-h"><div><h2>Thu chi</h2><p>${own?'Doanh thu, dòng tiền và chi phí — tách riêng từng chỉ số':'Ghi chi phí và xem chi trong ngày'}</p></div>
    <div class="tools">${own?`<button class="btn sec" onclick="exportFinance()">${icon('down','sm')} Xuất CSV</button>`:''}<button class="btn" onclick="openExpense()">${icon('plus','sm')} Ghi chi phí</button></div></div>`;
  if(own){
    h+=`<div class="flt"><div class="seg">${[['today','Hôm nay'],['7','7 ngày'],['month','Tháng này'],['30','30 ngày']].map(([k,l])=>`<button class="${FP===k?'on':''}" onclick="FP='${k}';render()">${l}</button>`).join('')}</div>
      <select class="in" style="width:200px" onchange="FC=this.value;render()"><option value="all">Mọi hạng mục chi</option>${Object.entries(EX_LB).map(([k,v])=>`<option value="${k}" ${FC===k?'selected':''}>${v}</option>`).join('')}</select></div>
      <div class="g3">${grp('Doanh thu ghi nhận',[['Doanh thu phòng',vnd(d.room)],['Doanh thu đồ uống',vnd(d.drink)],['Dịch vụ khác',vnd(d.other)],['Giảm giá','−'+vnd0(d.disc)+' đ','neg'],['Tổng ghi nhận',vnd(d.rec),'tot']],'Doanh thu của hoá đơn đã chốt. Tiền cọc và công nợ không nằm trong đây.')}
        ${grp('Dòng tiền',[['Thực thu',vnd(d.cash)],['Chi phí'+(FC==='all'?'':' ('+EX_LB[FC]+')'),'−'+vnd0(d.ex)+' đ','neg'],['Dòng tiền ròng',vnd(d.net),'tot']],'Thực thu = tiền đã nhận (chuyển khoản/QR chỉ tính sau khi xác nhận).')}
        ${grp('Số dư hiện tại',[['Tiền cọc đang giữ',vnd(deposHeld())],['Công nợ phải thu',vnd(debtTotal())]],'Cọc là khoản nợ phải trả cho khách, không phải doanh thu.')}</div>`;
  }
  const rows=own?d.exp.slice().sort((a,b)=>b.day-a.day):todayExp;
  h+=`<div class="sec">${own?'Chi phí trong kỳ':'Chi phí hôm nay'}</div>`;
  h+=rows.length?`<div class="tbw"><table class="dt"><thead><tr><th>Ngày</th><th>Hạng mục</th><th>Diễn giải</th><th class="r">Số tiền</th></tr></thead><tbody>${rows.map(e=>`<tr><td>${dt(e.day)}</td><td><span class="ch">${EX_LB[e.cat]||e.cat}</span></td><td>${esc(e.desc)}</td><td class="r num">${vnd(e.amt)}</td></tr>`).join('')}
    <tr><td colspan="3" class="nm">Tổng</td><td class="r num nm">${vnd(rows.reduce((t,e)=>t+e.amt,0))}</td></tr></tbody></table></div>`
    :`<div class="card">${emptyState('wallet','Chưa có chi phí','Bấm “Ghi chi phí” để thêm.')}</div>`;
  if(own){ const debts=INV.filter(i=>invOut(i)>0).sort((a,b)=>a.day-b.day);
    h+=`<div class="sec">Công nợ chưa thu</div>${debts.length?`<div class="tbw"><table class="dt"><thead><tr><th>Mã</th><th>Ngày</th><th>Khách</th><th class="r">Còn nợ</th><th class="r">Số ngày</th></tr></thead><tbody>${debts.slice(0,10).map(i=>`<tr class="cl" onclick="openInvoice(${i.id})"><td class="nm">HD-${i.id}</td><td>${dt(i.day)}</td><td>${invCust(i)?esc(invCust(i).n):'Khách lẻ'}</td><td class="r num" style="color:var(--bad);font-weight:600">${vnd(invOut(i))}</td><td class="r">${Math.round((NOW-i.day)/864e5)}</td></tr>`).join('')}</tbody></table></div>`:`<div class="card">${emptyState('check','Không có công nợ','')}</div>`}`; }
  return h;
}
function exportFinance(){ if(!isOwner()) return; const d=finData();
  downloadCSV('thu-chi.csv',[['Chỉ số','Giá trị (đ)'],['Doanh thu phòng',d.room],['Doanh thu đồ uống',d.drink],['Dịch vụ khác',d.other],['Giảm giá',d.disc],['Tổng ghi nhận',d.rec],['Thực thu',d.cash],['Chi phí',d.ex],['Dòng tiền ròng',d.net],['Cọc đang giữ',deposHeld()],['Công nợ phải thu',debtTotal()],[],['Ngày','Hạng mục','Diễn giải','Số tiền']].concat(d.exp.map(e=>[dt(e.day),EX_LB[e.cat]||e.cat,e.desc,e.amt]))); }

function vReports(){
  const own=isOwner(); if(!own) return emptyState('lock','Chỉ dành cho chủ nhà nghỉ','');
  return `<div class="page-h"><div><h2>Báo cáo</h2><p>Doanh thu, lãi/lỗ và công suất</p></div>
    <div class="tools"><button class="btn sec" onclick="exportInvoices()">${icon('down','sm')} Xuất hoá đơn CSV</button><button class="btn sec" onclick="exportFinance()">${icon('down','sm')} Xuất thu chi CSV</button></div></div>
    ${vReportsLegacy()}`;
}
