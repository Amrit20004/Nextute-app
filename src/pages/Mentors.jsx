import { useEffect, useState } from 'react'
import { Link, errMsg, fmtDate, inr, supabase, toast, useAuth, useQuery } from '../lib.jsx'
import { Empty, Field, Icon, Modal, Pill, Spinner } from '../components/ui.jsx'
import { checkout } from '../pay.js'

export const MENTOR_STATS = [
  { b: '500+', s: 'students mentored' },
  { b: '3000+', s: 'sessions on Nextute' },
  { b: '1 : 1', s: 'or small-group guidance' },
]

export function MentorAvatar({ m, size = 64 }) {
  const initials = (m.name || '?').split(/\s+/).map((w) => w[0]).slice(0, 2).join('').toUpperCase()
  return m.photo_url
    ? <img className="m-av" src={m.photo_url} alt="" style={{ width: size, height: size }} />
    : <div className="m-av ph" style={{ width: size, height: size, fontSize: size / 2.6 }}>{initials}</div>
}

export function MentorList() {
  const [exam, setExam] = useState('')
  const { data, loading } = useQuery(() => supabase.from('mentors').select('*').eq('is_active', true).order('sort_order').order('created_at'))
  const list = (data || []).filter((m) => !exam || m.exam === exam)
  const exams = [...new Set((data || []).map((m) => m.exam))]
  const minOne = Math.min(...(data || []).filter((m) => m.offers_one_on_one).map((m) => m.price_one_on_one), 999)
  const minGroup = Math.min(...(data || []).filter((m) => m.offers_group).map((m) => m.price_group), 349)

  return (
    <div className="container">
      <section className="m-hero">
        <div>
          <span className="eyebrow light">For JEE & NEET aspirants</span>
          <h1>Mentorship from IIT & AIIMS mentors</h1>
          <p>Get guided by someone who has cleared the exam you're preparing for: a study plan that works, regular check-ins and honest feedback.</p>
        </div>
        <div className="m-badges">
          {MENTOR_STATS.map((x) => <div key={x.s}><b>{x.b}</b><span>{x.s}</span></div>)}
        </div>
      </section>

      <div className="plan-row">
        <div className="plan-card">
          <div className="row-ic gap"><Icon name="user" /><b>One-on-one mentorship</b></div>
          <p className="muted sm">Personal sessions with your own mentor, a custom study plan and progress reviews.</p>
          <div className="plan-price"><b>{inr(minOne)}</b><span>/ month</span></div>
        </div>
        <div className="plan-card">
          <div className="row-ic gap"><Icon name="users" /><b>Group mentorship</b></div>
          <p className="muted sm">Live small-group sessions with the same mentor: strategy, doubts and motivation.</p>
          <div className="plan-price"><b>{inr(minGroup)}</b><span>/ month</span></div>
        </div>
      </div>

      <div className="section-head mt-l">
        <h2>Choose your mentor</h2>
        {exams.length > 1 && (
          <div className="chips">
            <button className={'chip-btn' + (!exam ? ' on' : '')} onClick={() => setExam('')}>All</button>
            {exams.map((e) => <button key={e} className={'chip-btn' + (exam === e ? ' on' : '')} onClick={() => setExam(e)}>{e}</button>)}
          </div>
        )}
      </div>
      {loading ? <Spinner /> : list.length === 0 ? (
        <Empty icon="spark" title="Mentors are being added">Check back soon, or call 7870730626 to get matched with a mentor.</Empty>
      ) : (
        <div className="grid-cards">
          {list.map((m) => (
            <Link key={m.id} to={`/mentor/${m.slug}`} className="mcard">
              <div className="row-ic gap">
                <MentorAvatar m={m} />
                <div className="grow">
                  <h3>{m.name}</h3>
                  <p className="muted sm">{[m.degree, m.college].filter(Boolean).join(' · ')}</p>
                  {m.achievement && <Pill tone="green">{m.achievement}</Pill>}
                </div>
              </div>
              {m.bio && <p className="sm clamp2 mt-s">{m.bio}</p>}
              <div className="chips mt-s"><Pill tone="teal">{m.exam}</Pill>{(m.subjects || []).slice(0, 3).map((s) => <Pill key={s}>{s}</Pill>)}</div>
              <div className="mcard-foot">
                {m.offers_one_on_one && <span><b>{inr(m.price_one_on_one)}</b> <span className="muted sm">1:1</span></span>}
                {m.offers_group && <span><b>{inr(m.price_group)}</b> <span className="muted sm">group</span></span>}
                <span className="btn sm">View</span>
              </div>
            </Link>
          ))}
        </div>
      )}
    </div>
  )
}

export function MentorDetail({ slug }) {
  const { user } = useAuth()
  const m = useQuery(() => supabase.from('mentors').select('*').eq('slug', slug).maybeSingle(), [slug])
  const subs = useQuery(() => m.data ? supabase.from('mentorship_subscriptions').select('*').eq('mentor_id', m.data.id).eq('user_id', user.id).eq('status', 'active') : Promise.resolve({ data: [] }), [m.data?.id])
  const [buy, setBuy] = useState(null)

  if (m.loading) return <Spinner />
  const x = m.data
  if (!x) return <div className="container narrow"><Empty icon="spark" title="Mentor not found" action={<Link className="btn" to="/mentorship">All mentors</Link>} /></div>
  const active = (plan) => (subs.data || []).find((s) => s.plan === plan)

  const plans = [
    x.offers_one_on_one && { id: 'one_on_one', name: 'One-on-one', icon: 'user', price: x.price_one_on_one, points: [`${x.one_on_one_sessions} personal sessions ${x.duration_label}`, 'Personal study plan & test analysis', 'Direct guidance from your mentor'] },
    x.offers_group && { id: 'group', name: 'Group', icon: 'users', price: x.price_group, points: [`${x.group_sessions} live group sessions ${x.duration_label}`, `Small batch of up to ${x.group_size} students`, 'Strategy, doubts & motivation'] },
  ].filter(Boolean)

  return (
    <div className="container">
      <div className="page-head"><div className="ph-left"><Link to="/mentorship" className="icon-btn" aria-label="Back"><Icon name="back" /></Link><h1>Mentor</h1></div></div>
      <div className="mentor-hero card pad-l">
        <MentorAvatar m={x} size={112} />
        <div className="grow">
          <h1>{x.name}</h1>
          <p className="lead-s">{[x.degree, x.college].filter(Boolean).join(', ')}</p>
          <div className="chips mt-s">
            {x.achievement && <Pill tone="green">{x.achievement}</Pill>}
            <Pill tone="teal">{x.exam} mentor</Pill>
            {(x.languages || []).length > 0 && <Pill>{x.languages.join(' / ')}</Pill>}
          </div>
        </div>
      </div>

      <div className="detail-grid mt">
        <div className="stack-lg">
          {x.bio && <section className="card pad"><h2>About</h2><p className="pre">{x.bio}</p></section>}
          {(x.highlights || []).length > 0 && (
            <section className="card pad"><h2>Highlights</h2><ul className="ticks">{x.highlights.map((h) => <li key={h}><Icon name="check" size={18} /> {h}</li>)}</ul></section>
          )}
          {(x.subjects || []).length > 0 && <section className="card pad"><h2>Subjects</h2><div className="chips">{x.subjects.map((s) => <Pill key={s}>{s}</Pill>)}</div></section>}
          {x.experience && <section className="card pad"><h2>Mentoring experience</h2><p className="pre">{x.experience}</p></section>}
        </div>
        <aside className="stack-lg">
          {plans.map((p) => {
            const a = active(p.id)
            return (
              <section key={p.id} className={'card pad plan-buy' + (p.id === 'one_on_one' ? ' featured' : '')}>
                <div className="row-ic gap"><Icon name={p.icon} /><h3 style={{ margin: 0 }}>{p.name} mentorship</h3></div>
                <div className="plan-price"><b>{inr(p.price)}</b><span>{x.duration_label}</span></div>
                <ul className="ticks sm">{p.points.map((t) => <li key={t}><Icon name="check" size={16} /> {t}</li>)}</ul>
                {a ? (
                  <>
                    <div className="alert ok sm">Active till {fmtDate(a.ends_at)}</div>
                    <button className="btn outline block" onClick={() => setBuy(p)}>Renew for another month</button>
                    <Link className="btn ghost block mt-s" to="/learn">Go to my sessions</Link>
                  </>
                ) : <button className="btn block lg" onClick={() => setBuy(p)}>Buy {p.name.toLowerCase()} – {inr(p.price)}</button>}
              </section>
            )
          })}
          <p className="muted sm center">Secure payment by Razorpay · UPI, cards, net banking</p>
        </aside>
      </div>
      <BuyModal mentor={x} plan={buy} onClose={() => setBuy(null)} onDone={() => { setBuy(null); subs.reload() }} />
    </div>
  )
}

function BuyModal({ mentor, plan, onClose, onDone }) {
  const { profile } = useAuth()
  const [f, setF] = useState({})
  const [busy, setBusy] = useState(false)
  useEffect(() => { if (plan) setF({ name: profile?.full_name || '', phone: profile?.phone || '', class_level: profile?.class_level || '', goal: '' }) }, [plan, profile])
  const set = (k) => (e) => setF({ ...f, [k]: e.target.value })
  async function pay(e) {
    e.preventDefault(); setBusy(true)
    try {
      await checkout({ kind: 'mentorship', mentor_id: mentor.id, plan: plan.id, ...f })
      toast(`Payment successful! Your mentorship with ${mentor.name} is active.`)
      onDone()
    } catch (err) { if (err.message !== 'Payment cancelled') toast(errMsg(err), 'err') }
    setBusy(false)
  }
  return (
    <Modal open={!!plan} onClose={onClose} title={plan ? `${plan.name} mentorship with ${mentor.name}` : ''}>
      {plan && (
        <form className="form-grid" onSubmit={pay}>
          <div className="full price-line"><span>{plan.name} mentorship · {mentor.duration_label}</span><b>{inr(plan.price)}</b></div>
          <Field label="Your name"><input required value={f.name || ''} onChange={set('name')} /></Field>
          <Field label="Mobile number"><input required inputMode="numeric" value={f.phone || ''} onChange={set('phone')} /></Field>
          <Field label="Class" full><input value={f.class_level || ''} onChange={set('class_level')} placeholder="11 / 12 / Dropper" /></Field>
          <Field label="What do you want help with?" full><textarea rows={3} value={f.goal || ''} onChange={set('goal')} placeholder="Target exam & rank, weak subjects, current coaching…" /></Field>
          <button className="btn block lg full" disabled={busy}>{busy ? 'Opening payment…' : `Pay ${inr(plan.price)}`}</button>
          <p className="muted sm full center">Your mentor will contact you within 24 hours to schedule the first session.</p>
        </form>
      )}
    </Modal>
  )
}

/* Student's mentorship: active plans + upcoming sessions (shown in My Learning and Home) */
export function MyMentorship() {
  const { user } = useAuth()
  const subs = useQuery(() => supabase.from('mentorship_subscriptions').select('*, mentors(name,slug,photo_url,college)').eq('user_id', user.id).in('status', ['active', 'expired']).order('ends_at', { ascending: false }), [user.id])
  const sess = useQuery(() => supabase.from('mentorship_sessions').select('*, mentors(name)').gte('starts_at', new Date(Date.now() - 2 * 3600e3).toISOString()).neq('status', 'cancelled').order('starts_at').limit(6), [user.id])
  const list = (subs.data || []).filter((s, i, a) => a.findIndex((x) => x.mentor_id === s.mentor_id && x.plan === s.plan) === i)
  if (!list.length) return null
  return (
    <section className="section-s">
      <div className="section-head"><h2>My mentorship</h2><Link to="/mentorship" className="more">Mentors <Icon name="chev" size={16} /></Link></div>
      <div className="mlist">
        {list.map((s) => {
          const live = s.status === 'active' && new Date(s.ends_at) > new Date()
          return (
            <Link key={s.id} to={`/mentor/${s.mentors?.slug}`} className="mitem">
              <MentorAvatar m={s.mentors || {}} size={46} />
              <div className="grow"><b>{s.mentors?.name}</b><span className="muted sm">{s.plan === 'group' ? 'Group' : 'One-on-one'} mentorship · {live ? `active till ${fmtDate(s.ends_at)}` : 'expired'}</span></div>
              {live ? <Pill tone="green">Active</Pill> : <span className="btn sm">Renew</span>}
            </Link>
          )
        })}
      </div>
      {(sess.data || []).length > 0 && (
        <div className="card mt">
          {sess.data.map((x) => (
            <div key={x.id} className="row-line">
              <div><b>{x.title}</b><div className="muted sm">{x.mentors?.name} · {x.kind === 'group' ? 'Group' : '1:1'} · {new Date(x.starts_at).toLocaleString('en-IN', { weekday: 'short', day: 'numeric', month: 'short', hour: 'numeric', minute: '2-digit' })}</div>{x.notes && <div className="sm">{x.notes}</div>}</div>
              {x.meeting_url ? <a className="btn sm" href={x.meeting_url} target="_blank" rel="noreferrer">Join</a> : <Pill>Link soon</Pill>}
            </div>
          ))}
        </div>
      )}
    </section>
  )
}
