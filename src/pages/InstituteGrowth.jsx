// Institute "Growth" area: visitor analytics, website, competitor analysis, contact Nextute, listing controls
import { useEffect, useState } from 'react'
import { Link, errMsg, fmtDateTime, go, supabase, toast, useAuth, useQuery } from '../lib.jsx'
import { Confirm, Empty, Field, Icon, Modal, PageHead, Pill, Spinner, Tabs } from '../components/ui.jsx'

const REQ = { website: 'Website request', competitor: 'Competitor analysis', contact: 'Institute contact' }

export default function InstituteGrowth() {
  const { user } = useAuth()
  const mine = useQuery(() => supabase.from('institutes').select('*').eq('owner_id', user.id).order('created_at'), [user.id])
  const [sel, setSel] = useState(null)
  const [tab, setTab] = useState('insights')
  useEffect(() => { if (mine.data?.length && !mine.data.find((x) => x.id === sel)) setSel(mine.data[0].id) }, [mine.data]) // eslint-disable-line
  if (mine.loading) return <Spinner />
  const list = mine.data || []
  if (!list.length) return <div className="container narrow"><Empty icon="pin" title="List your institute first" action={<Link className="btn" to="/dashboard">Create listing</Link>}>Once your institute is listed, see visitors, get a competitor analysis and more here.</Empty></div>
  const inst = list.find((x) => x.id === sel) || list[0]
  return (
    <div className="container">
      <PageHead title="Grow your institute" sub={inst.name} actions={list.length > 1 && <select value={inst.id} onChange={(e) => setSel(e.target.value)}>{list.map((x) => <option key={x.id} value={x.id}>{x.name}</option>)}</select>} />
      <Tabs value={tab} onChange={setTab} tabs={[
        { id: 'insights', label: 'Visitors', icon: 'chart' }, { id: 'website', label: 'Website', icon: 'ext' },
        { id: 'competitor', label: 'Competitor analysis', icon: 'search' }, { id: 'contact', label: 'Contact us', icon: 'mail' },
        { id: 'listing', label: 'Manage listing', icon: 'edit' }]} />
      {tab === 'insights' && <Insights inst={inst} />}
      {tab === 'website' && <Website inst={inst} onSaved={mine.reload} />}
      {tab === 'competitor' && <RequestForm kind="competitor" inst={inst} />}
      {tab === 'contact' && <RequestForm kind="contact" inst={inst} />}
      {tab === 'listing' && <ManageListing inst={inst} onDeleted={() => { mine.reload(); setTab('insights') }} />}
      {tab !== 'insights' && tab !== 'listing' && <MyRequests />}
    </div>
  )
}

function Insights({ inst }) {
  const { data, loading, error } = useQuery(() => supabase.rpc('institute_analytics', { iid: inst.id }), [inst.id])
  if (loading) return <Spinner />
  if (error) return <div className="alert err">{error.message}</div>
  const d = data || {}
  const days = d.daily || []
  const max = Math.max(1, ...days.map((x) => x.views))
  return (
    <div className="stack-lg">
      {inst.status !== 'approved' && <div className="alert">Your listing isn't live yet, so students can't visit it. Visitor numbers start once Nextute approves it.</div>}
      <div className="stats">
        <div className="stat"><span>Visits (30 days)</span><b>{d.views_30d ?? 0}</b></div>
        <div className="stat"><span>Unique visitors (30 days)</span><b>{d.visitors_30d ?? 0}</b></div>
        <div className="stat"><span>Total profile views</span><b>{d.total_views ?? 0}</b></div>
        <div className="stat"><span>Enquiries (30 days)</span><b>{d.enquiries_30d ?? 0}</b><em>{d.enquiries_total ?? 0} total</em></div>
        <div className="stat"><span>Saved by students</span><b>{d.shortlisted ?? 0}</b></div>
        <div className="stat"><span>Students on app</span><b>{d.members ?? 0}</b></div>
      </div>
      <section className="card pad">
        <h3>Daily visits – last 30 days</h3>
        <div className="vchart" role="img" aria-label="Daily visits chart">
          {days.map((x) => (
            <div key={x.day} className="vcol" title={`${new Date(x.day).toLocaleDateString('en-IN', { day: 'numeric', month: 'short' })}: ${x.views} visits`}>
              <i style={{ height: `${(x.views / max) * 100}%` }} />
            </div>
          ))}
        </div>
        <div className="row-ic between muted sm"><span>{days[0] && new Date(days[0].day).toLocaleDateString('en-IN', { day: 'numeric', month: 'short' })}</span><span>Today</span></div>
      </section>
      <section className="card pad">
        <h3>Get more students</h3>
        <ul className="ticks">
          <li><Icon name="check" size={18} /> Add a cover photo, faculty and timings: complete listings get more enquiries.</li>
          <li><Icon name="check" size={18} /> Ask current students to review you on Nextute.</li>
          <li><Icon name="check" size={18} /> Reply to enquiries within a day from Dashboard → Enquiries.</li>
        </ul>
      </section>
    </div>
  )
}

function Website({ inst, onSaved }) {
  const [url, setUrl] = useState(inst.website || '')
  const [busy, setBusy] = useState(false)
  useEffect(() => setUrl(inst.website || ''), [inst.id]) // eslint-disable-line
  async function save(e) {
    e.preventDefault(); setBusy(true)
    let v = url.trim(); if (v && !/^https?:\/\//.test(v)) v = 'https://' + v
    const { error } = await supabase.from('institutes').update({ website: v || null }).eq('id', inst.id)
    setBusy(false)
    if (error) return toast(errMsg(error), 'err')
    toast('Website link saved on your listing'); onSaved()
  }
  return (
    <div className="grid2-l">
      <form className="card pad" onSubmit={save}>
        <h3>Your website on Nextute</h3>
        <p className="muted sm">Students see this link on your institute page.</p>
        <Field label="Website address"><input value={url} onChange={(e) => setUrl(e.target.value)} placeholder="www.yourinstitute.com" /></Field>
        <button className="btn mt" disabled={busy}>{busy ? 'Saving…' : 'Save link'}</button>
      </form>
      <RequestForm kind="website" inst={inst} compact />
    </div>
  )
}

function RequestForm({ kind, inst, compact }) {
  const { user, profile } = useAuth()
  const [f, setF] = useState({})
  const [busy, setBusy] = useState(false)
  const [sent, setSent] = useState(false)
  useEffect(() => { setF({ name: profile?.full_name || '', phone: profile?.phone || inst.phone || '', competitors: '', focus: [], pages: [], message: '' }); setSent(false) }, [kind, inst.id, profile])
  const set = (k) => (e) => setF({ ...f, [k]: e.target.value })
  const toggle = (k, v) => setF({ ...f, [k]: f[k].includes(v) ? f[k].filter((x) => x !== v) : [...f[k], v] })
  const meta = {
    website: { title: 'Get a website built by Nextute', sub: 'A fast, mobile-friendly website for your institute, connected to your Nextute listing.', icon: 'ext' },
    competitor: { title: 'Free competitor analysis', sub: 'We compare your institute with others nearby (fees, results, reviews, online presence) and send you a report with ideas to get more admissions.', icon: 'search' },
    contact: { title: 'Contact the Nextute team', sub: 'Questions about your listing, the institute app, partnerships or anything else.', icon: 'mail' },
  }[kind]
  async function send(e) {
    e.preventDefault(); setBusy(true)
    const lines = [
      `Institute: ${inst.name} (${inst.area}, ${inst.city})`, `Listing: ${window.location.origin}/#/institute/${inst.slug}`,
      kind === 'competitor' && `Competitors: ${f.competitors || 'Nextute to identify'}`,
      kind === 'competitor' && f.focus.length && `Focus: ${f.focus.join(', ')}`,
      kind === 'website' && f.pages.length && `Wants: ${f.pages.join(', ')}`,
      f.message && `Message: ${f.message}`,
    ].filter(Boolean).join('\n')
    const { error } = await supabase.from('support_tickets').insert({ user_id: user.id, name: f.name, phone: f.phone, email: user.email, category: REQ[kind], subject: `${REQ[kind]} – ${inst.name}`, message: lines })
    setBusy(false)
    if (error) return toast(errMsg(error), 'err')
    setSent(true); toast('Request sent to the Nextute team')
  }
  if (sent) return <div className="card pad center"><div className="ticon big ok"><Icon name="check" size={28} /></div><h3>Request received</h3><p className="muted">Our team will contact you within 1–2 working days.</p><button className="btn ghost" onClick={() => setSent(false)}>Send another</button></div>
  return (
    <form className={'card pad' + (compact ? '' : '-l')} onSubmit={send}>
      <div className="row-ic gap"><div className="m-ic"><Icon name={meta.icon} /></div><div><h3 style={{ margin: 0 }}>{meta.title}</h3><p className="muted sm" style={{ margin: 0 }}>{meta.sub}</p></div></div>
      <div className="form-grid mt">
        <Field label="Your name"><input required value={f.name || ''} onChange={set('name')} /></Field>
        <Field label="Phone"><input required value={f.phone || ''} onChange={set('phone')} /></Field>
        {kind === 'competitor' && (
          <>
            <Field label="Competitors you want compared" hint="Names, or leave blank and we'll find them" full><input value={f.competitors || ''} onChange={set('competitors')} /></Field>
            <div className="full"><span className="lbl">What should we compare?</span>
              <div className="chips mt-s">{['Fees', 'Results', 'Reviews & ratings', 'Faculty', 'Online presence', 'Batch timings'].map((x) => <button type="button" key={x} className={'chip-btn' + (f.focus?.includes(x) ? ' on' : '')} onClick={() => toggle('focus', x)}>{x}</button>)}</div>
            </div>
          </>
        )}
        {kind === 'website' && (
          <div className="full"><span className="lbl">What do you need?</span>
            <div className="chips mt-s">{['Home & courses', 'Results / toppers', 'Admission form', 'Online fee payment', 'Blog / notices', 'Own domain'].map((x) => <button type="button" key={x} className={'chip-btn' + (f.pages?.includes(x) ? ' on' : '')} onClick={() => toggle('pages', x)}>{x}</button>)}</div>
          </div>
        )}
        <Field label={kind === 'contact' ? 'Message' : 'Anything else?'} full><textarea rows={3} required={kind === 'contact'} value={f.message || ''} onChange={set('message')} /></Field>
        <button className="btn block full" disabled={busy}>{busy ? 'Sending…' : 'Send request'}</button>
      </div>
    </form>
  )
}

function MyRequests() {
  const { user } = useAuth()
  const { data } = useQuery(() => supabase.from('support_tickets').select('*').eq('user_id', user.id).in('category', Object.values(REQ)).order('created_at', { ascending: false }).limit(10), [user.id])
  if (!(data || []).length) return null
  return (
    <section className="mt-l">
      <h3>Your requests</h3>
      <div className="card">{data.map((t) => <div key={t.id} className="row-line"><div><b>{t.category}</b><div className="muted sm">{fmtDateTime(t.created_at)}</div>{t.admin_note && <div className="sm">Reply: {t.admin_note}</div>}</div><Pill tone={t.status === 'resolved' ? 'green' : 'amber'}>{t.status.replace('_', ' ')}</Pill></div>)}</div>
    </section>
  )
}

function ManageListing({ inst, onDeleted }) {
  const [open, setOpen] = useState(false)
  const [text, setText] = useState('')
  const [busy, setBusy] = useState(false)
  async function del() {
    setBusy(true)
    const { error } = await supabase.rpc('delete_my_institute', { iid: inst.id })
    setBusy(false)
    if (error) return toast(errMsg(error), 'err')
    toast('Listing deleted'); setOpen(false); onDeleted(); go('/dashboard')
  }
  return (
    <div className="stack-lg">
      <section className="card pad row-ic gap between wrap">
        <div><h3 style={{ margin: 0 }}>Edit listing</h3><p className="muted sm" style={{ margin: 0 }}>Update details, photos, fees, courses and timings.</p></div>
        <Link className="btn" to="/dashboard">Edit in dashboard</Link>
      </section>
      {inst.status === 'approved' && (
        <section className="card pad row-ic gap between wrap">
          <div><h3 style={{ margin: 0 }}>View public page</h3><p className="muted sm" style={{ margin: 0 }}>See your page the way students see it.</p></div>
          <Link className="btn outline" to={`/institute/${inst.slug}`}>Open</Link>
        </section>
      )}
      <section className="card pad danger-zone">
        <h3>Delete listing</h3>
        <p className="muted sm">Removes {inst.name} from Nextute along with its enquiries, reviews, students, lectures, notes, planner and tests. This cannot be undone.</p>
        <Confirm text="Are you sure?" onYes={() => setOpen(true)} className="btn danger sm"><Icon name="trash" size={16} /> Delete this listing</Confirm>
      </section>
      <Modal open={open} onClose={() => setOpen(false)} title="Delete listing">
        <p>Type the institute name <b>{inst.name}</b> to confirm.</p>
        <Field label="Institute name"><input value={text} onChange={(e) => setText(e.target.value)} /></Field>
        <button className="btn danger block mt" disabled={text.trim() !== inst.name.trim() || busy} onClick={del}>{busy ? 'Deleting…' : 'Delete permanently'}</button>
      </Modal>
    </div>
  )
}
