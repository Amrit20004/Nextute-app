import { useEffect, useState } from 'react'
import { Link, SUPPORT, errMsg, supabase, toast, useAuth } from '../lib.jsx'
import { Field, Icon } from '../components/ui.jsx'

const POINTS = [
  { icon: 'user', t: 'Your own mentor', d: 'A personal mentor from IIT (JEE) or AIIMS (NEET) who has cleared the exam you are preparing for.' },
  { icon: 'cal', t: 'Regular 1:1 sessions', d: 'Monthly one-on-one sessions, split into two parts, to plan, review and fix weak areas.' },
  { icon: 'chart', t: 'Study plan & tracking', d: 'A realistic weekly plan, test analysis and strategy that fits your coaching schedule.' },
  { icon: 'spark', t: 'Doubts & motivation', d: 'Guidance on how to approach doubts, revision and exam temperament, from people who did it.' },
]

export default function Mentorship() {
  const { user, profile } = useAuth()
  const [f, setF] = useState({ name: '', phone: '', email: '', exam: 'JEE', class_level: '', message: '' })
  const [busy, setBusy] = useState(false)
  const [done, setDone] = useState(false)
  useEffect(() => { if (profile) setF((x) => ({ ...x, name: profile.full_name || '', phone: profile.phone || '', email: profile.email || '', class_level: profile.class_level || '' })) }, [profile])
  const set = (k) => (e) => setF({ ...f, [k]: e.target.value })

  async function submit(e) {
    e.preventDefault(); setBusy(true)
    const { error } = await supabase.from('mentorship_requests').insert({ ...f, user_id: user.id })
    setBusy(false)
    if (error) return toast(errMsg(error), 'err')
    setDone(true); toast('Request received! Our team will call you shortly.')
  }

  return (
    <div className="container">
      <section className="m-hero">
        <div>
          <span className="eyebrow light">For JEE & NEET aspirants</span>
          <h1>1:1 mentorship from IIT & AIIMS mentors</h1>
          <p>Get a mentor who has been exactly where you are. Personal guidance, a plan that works, and someone to keep you on track.</p>
          <div className="m-price"><b>₹999</b><span>/ month</span></div>
        </div>
        <div className="m-badges">
          <div><b>10</b><span>IIT mentors for JEE</span></div>
          <div><b>3</b><span>AIIMS mentors for NEET</span></div>
          <div><b>1 : 1</b><span>Personal mentorship</span></div>
        </div>
      </section>

      <div className="m-grid">
        <div className="m-points">
          {POINTS.map((p) => (
            <div key={p.t} className="m-point"><div className="m-ic"><Icon name={p.icon} /></div><div><b>{p.t}</b><p className="muted">{p.d}</p></div></div>
          ))}
        </div>

        <div className="card pad-l">
          {done ? (
            <div className="center">
              <div className="ticon big ok"><Icon name="check" size={30} /></div>
              <h2>We've got your request</h2>
              <p className="muted">The Nextute team will call you within 24 hours to match you with a mentor. Questions? Call {SUPPORT.phone}.</p>
              <Link to="/learn" className="btn">Go to My Learning</Link>
            </div>
          ) : !user ? (
            <div className="center">
              <h2>Book a free intro call</h2>
              <p className="muted">Create a free account or log in to request your mentor.</p>
              <Link to="/signup?next=/mentorship" className="btn block">Create free account</Link>
              <Link to="/login?next=/mentorship" className="btn ghost block mt-s">Log in</Link>
            </div>
          ) : (
            <form className="form-grid" onSubmit={submit}>
              <h2 className="full">Book a free intro call</h2>
              <Field label="Name"><input required value={f.name} onChange={set('name')} /></Field>
              <Field label="Mobile"><input required value={f.phone} onChange={set('phone')} inputMode="numeric" /></Field>
              <Field label="Preparing for"><select value={f.exam} onChange={set('exam')}><option>JEE</option><option>NEET</option><option>Other</option></select></Field>
              <Field label="Class"><input value={f.class_level} onChange={set('class_level')} placeholder="11 / 12 / Dropper" /></Field>
              <Field label="Email" full><input type="email" value={f.email} onChange={set('email')} /></Field>
              <Field label="Anything we should know?" full><textarea rows={3} value={f.message} onChange={set('message')} placeholder="Current coaching, weak subjects, target rank…" /></Field>
              <button className="btn block lg full" disabled={busy}>{busy ? 'Sending…' : 'Request my mentor'}</button>
            </form>
          )}
        </div>
      </div>
    </div>
  )
}
