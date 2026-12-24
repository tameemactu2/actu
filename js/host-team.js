const hostTeam = (() => {
  const el = id => document.getElementById(id);
  const box = el('host-team'), list = el('host-list'), form = el('host-invite');
  const notice = el('host-notice'), link = el('host-link');
  const labels = {events:'مسؤول الأنشطة',articles:'مسؤول المقالات',full:'هوست كامل'};
  let generation = 0;
  function reset() {
    generation++;
    box.classList.add('hidden');
    list.replaceChildren();
    notice.textContent = '';
  }

  async function load() {
    const current = generation;
    try {
      const owner = await sb.rpc('asc_owner');
      if (owner.error || owner.data !== true || current !== generation) return;
      box.classList.remove('hidden');
      const {data,error} = await sb.rpc('asc_hosts');
      if (current !== generation) return;
      if (error) throw error;
      list.replaceChildren();
      if (!data.length) list.textContent = 'ما فيه هوست إضافي حاليًا.';
      for (const entry of data) {
        const row = document.createElement('li');
        row.style.cssText = 'display:flex;align-items:center;gap:12px;flex-wrap:wrap;padding:12px 0;border-top:1px solid var(--mint)';
        const email = document.createElement('bdi');
        email.style.cssText = 'overflow-wrap:anywhere;flex:1 1 190px';
        email.textContent = entry.address;
        const revoke = document.createElement('button');
        revoke.type = 'button';
        revoke.className = 'btn btn-outline-teal btn-sm';
        revoke.textContent = 'سحب الصلاحية';
        revoke.onclick = async () => {
          if (!confirm('سحب صلاحية إدارة الموقع من ' + entry.address + '؟ بيبقى الحساب موجود.')) return;
          revoke.disabled = true;
          try {
            const result = await sb.rpc('asc_revoke',{member_id:entry.member_id});
            if (current !== generation) return;
            if (result.error) throw result.error;
            notice.textContent = 'تم سحب الصلاحية.';
            await load();
          } catch {
            if (current === generation) notice.textContent = 'تعذّر تأكيد سحب الصلاحية. حدّث الصفحة.';
          } finally { revoke.disabled = false; }
        };
        const edit = document.createElement('button');
        edit.type = 'button';
        edit.className = 'btn btn-outline-teal btn-sm';
        edit.textContent = 'تغيير الصلاحية';
        edit.onclick = () => {
          el('invite-email').value = entry.address;
          el('invite-role').value = entry.access_role;
          el('invite-role').focus();
        };
        row.append(email,labels[entry.access_role],entry.confirmed ? 'مفعّل' : 'بانتظار تأكيد البريد',edit,revoke);
        list.append(row);
      }
    } catch {
      if (current === generation) notice.textContent = 'تعذّر تحميل قائمة الهوست.';
    }
  }

  form.onsubmit = async event => {
    event.preventDefault();
    const role = el('invite-role').value;
    if (!Object.hasOwn(labels,role)) return;
    const email = el('invite-email').value.trim().toLowerCase();
    const button = form.querySelector('button');
    if (button.disabled || !confirm('منح صلاحية «' + labels[role] + '» بما فيها الحذف إلى ' + email + '؟ إذا ما عنده حساب بنرسل له دعوة بالبريد.')) return;
    const current = generation;
    button.disabled = true;
    notice.textContent = 'جارٍ التحقق من الحساب…';
    try {
      const {data:{session}} = await sb.auth.getSession();
      if (!session || current !== generation) return;
      const existing = await sb.rpc('asc_grant',{address:email, requested_role:role, invited_id:null});
      if (current !== generation) return;
      if (existing.error) throw Error();
      if (existing.data === true) {
        form.reset();
        notice.textContent = 'تم تحديث صلاحية الحساب الموجود.';
        await load();
        return;
      }
      const response = await fetch('/api/host-invite',{
        method:'POST',redirect:'error',
        headers:{Authorization:'Bearer '+session.access_token,'Content-Type':'application/json'},
        body:JSON.stringify({email,role})
      });
      const result = await response.json();
      if (current !== generation) return;
      if (!response.ok) throw Error();
      form.reset();
      notice.textContent = result.code === 'existing'
        ? 'تم منح الحساب الموجود الصلاحية. يقدر يطلب رابط دخول من صفحة الهوست.'
        : 'أرسلنا الدعوة. تتفعّل الصلاحية بعد تأكيد البريد.';
      await load();
    } catch {
      if (current === generation) notice.textContent = 'تعذّر تأكيد الإضافة. راجع قائمة الهوست وإعدادات البريد قبل المحاولة مجددًا.';
    } finally { button.disabled = false; }
  };

  // Passwordless access for invited users only. Never create accounts here.
  if (location.origin === 'https://asc-ksu.com') {
    void (async () => {
      try {
        const ready = await sb.rpc('asc_access_ready');
        if (ready.data === true) link.classList.remove('hidden');
      } catch { /* Keep password login available during rollout. */ }
    })();
  }
  link.onclick = async () => {
    const email = el('email');
    if (!email.value.trim() || !email.checkValidity()) {
      showAlert(loginAlert,'أدخل بريدك أولًا.');
      return;
    }
    link.disabled = true;
    try {
      await sb.auth.signInWithOtp({email:email.value.trim(), options:{
        shouldCreateUser:false, emailRedirectTo:'https://asc-ksu.com/host'
      }});
    } catch { /* preserve a uniform response */ }
    finally {
      showAlert(loginAlert,'إذا حسابك مسجّل، شيّك على بريدك ومجلد الرسائل غير المرغوبة.',true);
      link.disabled = false;
    }
  };
  return {reset,load};
})();
