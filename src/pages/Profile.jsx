import { useEffect, useState } from 'react'
import { Link, SUPPORT, errMsg, supabase, toast, useAuth } from '../lib.jsx'
import { Field, Icon, Modal, PageHead, Pill } from '../components/ui.jsx'

export default function Profile() {
  const { user, profile, refresh, signOut } = useAuth()
  const [f, setF] = useState({ full_name: '', phone: '', city: '', class_level: '' })
  const [busy, setBusy] = useState(false)
  const [help, setHelp] = useState(false)
  const [del, setDel] = useState(false)
  useEffect(() => { if (profile) setF({ full_name: profile.full_name || '', phone: profile.phone || '', city: profile.city || '', class_level: profile.class_level || '' }) }, [profile])
  const set = (k) => (e) => setF({ ...f, [k]: e.target.value })
  async function save(e) {
    e.preventDefault(); setBusy(true)
    const { error } = await supabase.from('profiles').update(f).eq('id', user.id)
    setBusy(false)
    if (error) return toast(errMsg(error), 'err')
    toast('Profile saved'); refresh()
  }
  const roleLabel = { student: 'Student', institute: 'Institute', admin: 'Nextute Admin', mentor: 'Mentor' }[profile?.role] || 'Student'
  return (
    <div className="container narrow">
      <PageHead title="Profile" />
      <div className="card pad-l">
        <div className="row-ic gap mb">
          <span className="avatar lg">{(f.full_name || user.email)[0].toUpperCase()}</span>
          <div><b>{f.full_name || 'Your name'}</b><div className="muted sm">{user.email}</div><Pill tone="teal">{roleLabel}</Pill></div>
        </div>
        <form className="form-grid" onSubmit={save}>
          <Field label="Full name"><input value={f.full_name} onChange={set('full_name')} /></Field>
          <Field label="Mobile"><input value={f.phone} onChange={set('phone')} /></Field>
          <Field label="City"><input value={f.city} onChange={set('city')} /></Field>
          {profile?.role === 'student' && <Field label="Class"><input value={f.class_level} onChange={set('class_level')} /></Field>}
          <button className="btn full" disabled={busy}>{busy ? 'Saving…' : 'Save profile'}</button>
        </form>
      </div>
      <div className="card menu mt">
        {profile?.role === 'institute' && <Link to="/dashboard" className="menu-a"><Icon name="grid" /> Institute dashboard <Icon name="chev" size={16} /></Link>}
        {profile?.role === 'admin' && <Link to="/admin" className="menu-a"><Icon name="shield" /> Admin panel <Icon name="chev" size={16} /></Link>}
        {profile?.role === 'student' && <Link to="/learn" className="menu-a"><Icon name="book" /> My Learning <Icon name="chev" size={16} /></Link>}
        <button className="menu-a" onClick={() => setHelp(true)}><Icon name="mail" /> Help & support <Icon name="chev" size={16} /></button>
        <a className="menu-a" href={SUPPORT.site} target="_blank" rel="noreferrer"><Icon name="ext" /> nextute.com <Icon name="chev" size={16} /></a>
        <a className="menu-a" href="/privacy.html" target="_blank" rel="noreferrer"><Icon name="shield" /> Privacy policy <Icon name="chev" size={16} /></a>
        <button className="menu-a danger" onClick={signOut}><Icon name="logout" /> Log out</button>
      </div>
      <button className="linkbtn danger-t mt" onClick={() => setDel(true)}>Delete my account</button>
      <HelpModal open={help} onClose={() => setHelp(false)} profile={profile} user={user} />
      <DeleteModal open={del} onClose={() => setDel(false)} onDone={signOut} />
    </div>
  )
}

function HelpModal({ open, onClose, profile, user }) {
  const [f, setF] = useState({ category: 'General', subject: '', message: '' })
  const [busy, setBusy] = useState(false)
  async function send(e) {
    e.preventDefault(); setBusy(true)
    const { error } = await supabase.from('support_tickets').insert({ ...f, user_id: user.id, name: profile?.full_name || user.email, email: user.email, phone: profile?.phone })
    setBusy(false)
    if (error) return toast(errMsg(error), 'err')
    toast('Ticket raised. We will get back to you soon.'); setF({ category: 'General', subject: '', message: '' }); onClose()
  }
  return (
    <Modal open={open} onClose={onClose} title="Help & support">
      <p className="muted sm">Call <a href={`tel:${SUPPORT.phone}`}>{SUPPORT.phone}</a> or email <a href={`mailto:${SUPPORT.email}`}>{SUPPORT.email}</a>, or raise a ticket:</p>
      <form className="stack" onSubmit={send}>
        <Field label="Topic"><select value={f.category} onChange={(e) => setF({ ...f, category: e.target.value })}>{['General', 'Account', 'Institute', 'Course / Payment', 'Tests', 'Mentorship', 'Bug'].map((c) => <option key={c}>{c}</option>)}</select></Field>
        <Field label="Subject"><input value={f.subject} onChange={(e) => setF({ ...f, subject: e.target.value })} /></Field>
        <Field label="Message"><textarea required rows={4} value={f.message} onChange={(e) => setF({ ...f, message: e.target.value })} /></Field>
        <button className="btn" disabled={busy}>{busy ? 'Sending…' : 'Send'}</button>
      </form>
    </Modal>
  )
}

function DeleteModal({ open, onClose, onDone }) {
  const [text, setText] = useState('')
  const [busy, setBusy] = useState(false)
  async function go() {
    setBusy(true)
    const { data, error } = await supabase.rpc('delete_my_account')
    setBusy(false)
    if (error) return toast(errMsg(error), 'err')
    if (data === 'requested') { toast('Deletion requested. Our team will delete your account and data within 7 days.'); onClose(); return }
    toast('Your account has been deleted'); onDone()
  }
  return (
    <Modal open={open} onClose={onClose} title="Delete account">
      <p>This permanently deletes your Nextute account and your data: profile, enquiries, reviews, saved institutes, institute memberships and test results. This cannot be undone.</p>
      <p className="muted sm">Accounts that own an institute listing or have a paid course are deleted by our team within 7 days, as we must keep payment records.</p>
      <Field label='Type DELETE to confirm'><input value={text} onChange={(e) => setText(e.target.value)} /></Field>
      <button className="btn danger block mt" disabled={text !== 'DELETE' || busy} onClick={go}>{busy ? 'Deleting…' : 'Delete my account'}</button>
    </Modal>
  )
}
