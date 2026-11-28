import { useEffect, useState } from 'react'
import { arrToList, errMsg, fmtDate, fmtDateTime, fromLocalInput, listToArr, supabase, toLocalInput, toast, uploadFile, useAuth, useQuery } from '../lib.jsx'
import { Confirm, Empty, Field, Icon, Modal, Pill, Spinner, Tabs } from '../components/ui.jsx'
import { MentorAvatar } from './Mentors.jsx'
import CourseContent from './CourseContent.jsx'

const planName = (p) => (p === 'group' ? 'Group' : 'One-on-one')

export default function MentorDash() {
  const { user } = useAuth()
  const me = useQuery(() => supabase.from('mentors').select('*').eq('user_id', user.id).maybeSingle(), [user.id])
  const [tab, setTab] = useState('overview')
  if (me.loading) return <Spinner />
  const m = me.data
  return (
    <div className="container">
      <div className="dash-head">
        <div className="row-ic gap">
          {m ? <MentorAvatar m={m} size={60} /> : <div className="mav lg"><Icon name="user" /></div>}
          <div><h1>{m ? m.name : 'Mentor dashboard'}</h1><span className="muted sm">{m ? [m.degree, m.college].filter(Boolean).join(' · ') : 'Courses you teach'}</span></div>
        </div>
      </div>
      {!m && <div className="alert">Your mentor profile isn't linked yet. Ask the Nextute team to add you as a mentor with this email ({user.email}); it links automatically the next time you log in.</div>}
      <Tabs value={tab} onChange={setTab} tabs={[
        ...(m ? [{ id: 'overview', label: 'Overview', icon: 'chart' }, { id: 'students', label: 'Students', icon: 'users' }, { id: 'sessions', label: 'Sessions', icon: 'cal' }] : []),
        { id: 'courses', label: 'My courses', icon: 'play' },
        ...(m ? [{ id: 'profile', label: 'My profile', icon: 'edit' }] : [])]} />
      {m && tab === 'overview' && <Overview m={m} goTab={setTab} />}
      {m && tab === 'students' && <Students m={m} />}
      {m && tab === 'sessions' && <Sessions m={m} />}
      {(tab === 'courses' || !m) && <MyCourses />}
      {m && tab === 'profile' && <ProfileEdit m={m} onSaved={me.reload} />}
    </div>
  )
}

function useSubs(m) {
  return useQuery(() => supabase.from('mentorship_subscriptions').select('*').eq('mentor_id', m.id).in('status', ['active', 'expired']).order('created_at', { ascending: false }), [m.id])
}

function Overview({ m, goTab }) {
  const subs = useSubs(m)
  const sess = useQuery(() => supabase.from('mentorship_sessions').select('*').eq('mentor_id', m.id).gte('starts_at', new Date(Date.now() - 3600e3).toISOString()).neq('status', 'cancelled').order('starts_at').limit(8), [m.id])
  if (subs.loading) return <Spinner />
  const active = (subs.data || []).filter((s) => s.status === 'active' && new Date(s.ends_at) > new Date())
  const expiring = active.filter((s) => new Date(s.ends_at) - Date.now() < 7 * 86400000)
  return (
    <div className="stack-lg">
      <div className="stats">
        <button className="stat" onClick={() => goTab('students')}><span>Active 1:1 students</span><b>{active.filter((s) => s.plan === 'one_on_one').length}</b></button>
        <button className="stat" onClick={() => goTab('students')}><span>Group students</span><b>{active.filter((s) => s.plan === 'group').length}</b></button>
        <button className="stat" onClick={() => goTab('sessions')}><span>Upcoming sessions</span><b>{(sess.data || []).length}</b></button>
        <div className="stat"><span>Renewals due (7 days)</span><b>{expiring.length}</b></div>
      </div>
      <section className="card pad">
        <div className="section-head"><h3>Upcoming sessions</h3><button className="linkbtn" onClick={() => goTab('sessions')}>Schedule</button></div>
        {(sess.data || []).length === 0 ? <p className="muted">No sessions scheduled. Plan your next session for your students.</p> : sess.data.map((x) => (
          <div key={x.id} className="row-line"><div><b>{x.title}</b><div className="muted sm">{x.kind === 'group' ? 'Group session' : '1:1 session'} · {fmtDateTime(x.starts_at)}</div></div>{x.meeting_url && <a className="btn sm" href={x.meeting_url} target="_blank" rel="noreferrer">Join</a>}</div>
        ))}
      </section>
    </div>
  )
}

function Students({ m }) {
  const subs = useSubs(m)
  const [plan, setPlan] = useState('')
  if (subs.loading) return <Spinner />
  const list = (subs.data || []).filter((s) => !plan || s.plan === plan)
  if (!(subs.data || []).length) return <Empty icon="users" title="No students yet">Students who buy your mentorship appear here.</Empty>
  return (
    <div>
      <div className="seg small mb">{[['', 'All'], ['one_on_one', 'One-on-one'], ['group', 'Group']].map(([k, l]) => <button key={k} className={plan === k ? 'on' : ''} onClick={() => setPlan(k)}>{l}</button>)}</div>
      <div className="table-wrap">
        <table className="table">
          <thead><tr><th>Student</th><th>Plan</th><th>Contact</th><th>Valid till</th></tr></thead>
          <tbody>{list.map((s) => {
            const live = s.status === 'active' && new Date(s.ends_at) > new Date()
            return (
              <tr key={s.id}>
                <td><b>{s.student_name}</b><div className="muted sm">{s.class_level}{s.goal ? ` · “${s.goal}”` : ''}</div></td>
                <td><Pill tone={s.plan === 'group' ? 'teal' : 'green'}>{planName(s.plan)}</Pill></td>
                <td className="sm"><a href={`tel:${s.student_phone}`}>{s.student_phone}</a><div className="muted">{s.student_email}</div><a href={`https://wa.me/91${(s.student_phone || '').slice(-10)}`} target="_blank" rel="noreferrer">WhatsApp</a></td>
                <td><Pill tone={live ? 'green' : 'red'}>{live ? fmtDate(s.ends_at) : 'Expired'}</Pill></td>
              </tr>
            )
          })}</tbody>
        </table>
      </div>
    </div>
  )
}

function Sessions({ m }) {
  const { data, loading, reload } = useQuery(() => supabase.from('mentorship_sessions').select('*, mentorship_subscriptions(student_name)').eq('mentor_id', m.id).order('starts_at', { ascending: false }).limit(200), [m.id])
  const subs = useSubs(m)
  const [edit, setEdit] = useState(null)
  async function upd(x, patch) { const { error } = await supabase.from('mentorship_sessions').update(patch).eq('id', x.id); if (error) toast(errMsg(error), 'err'); else reload() }
  async function del(x) { const { error } = await supabase.from('mentorship_sessions').delete().eq('id', x.id); if (error) toast(errMsg(error), 'err'); else reload() }
  const now = Date.now()
  const upcoming = (data || []).filter((x) => new Date(x.starts_at).getTime() + x.duration_min * 60000 >= now).reverse()
  const past = (data || []).filter((x) => !upcoming.includes(x))
  const row = (x) => (
    <div key={x.id} className={'slot' + (x.status === 'cancelled' ? ' cancelled' : '')}>
      <div className="slot-time"><b>{new Date(x.starts_at).toLocaleDateString('en-IN', { day: 'numeric', month: 'short' })}</b><span className="muted sm">{new Date(x.starts_at).toLocaleTimeString('en-IN', { hour: 'numeric', minute: '2-digit' })}</span></div>
      <div className="slot-body">
        <div className="row-ic gap wrap"><b>{x.title}</b><Pill tone={x.kind === 'group' ? 'teal' : 'green'}>{x.kind === 'group' ? 'Group' : x.mentorship_subscriptions?.student_name || '1:1'}</Pill>{x.status !== 'planned' && <Pill tone={x.status === 'done' ? 'green' : 'red'}>{x.status}</Pill>}</div>
        <div className="muted sm">{x.duration_min} min{x.notes ? ` · ${x.notes}` : ''}</div>
        {x.meeting_url && <a className="sm" href={x.meeting_url} target="_blank" rel="noreferrer">{x.meeting_url}</a>}
      </div>
      <div className="slot-actions">
        {x.status === 'planned' && <button className="btn ghost sm" onClick={() => upd(x, { status: 'done' })} title="Mark done"><Icon name="check" size={16} /></button>}
        {x.status === 'planned' && <button className="btn ghost sm" onClick={() => upd(x, { status: 'cancelled' })}>Cancel</button>}
        <button className="btn ghost sm" onClick={() => setEdit(x)}><Icon name="edit" size={16} /></button>
        <Confirm text="Delete?" onYes={() => del(x)}><Icon name="trash" size={16} /></Confirm>
      </div>
    </div>
  )
  return (
    <div>
      <div className="toolbar"><h2 className="grow">Sessions</h2><button className="btn" onClick={() => setEdit({})}><Icon name="plus" size={18} /> Schedule session</button></div>
      {loading ? <Spinner /> : (
        <>
          <h3>Upcoming</h3>
          {upcoming.length ? upcoming.map(row) : <p className="muted">Nothing scheduled.</p>}
          {past.length > 0 && <><h3 className="mt-l">Past</h3>{past.slice(0, 30).map(row)}</>}
        </>
      )}
      <SessionModal m={m} subs={(subs.data || []).filter((s) => s.status === 'active')} item={edit} onClose={() => setEdit(null)} onSaved={() => { setEdit(null); reload() }} />
    </div>
  )
}

function SessionModal({ m, subs, item, onClose, onSaved }) {
  const [f, setF] = useState({})
  useEffect(() => {
    if (!item) return
    const d = new Date(); d.setDate(d.getDate() + 1); d.setHours(18, 0, 0, 0)
    setF({ kind: item.kind || 'one_on_one', subscription_id: item.subscription_id || '', title: item.title || 'Mentorship session', starts_at: toLocalInput(item.starts_at || d), duration_min: item.duration_min || 60, meeting_url: item.meeting_url || '', notes: item.notes || '' })
  }, [item])
  const set = (k) => (e) => setF({ ...f, [k]: e.target.value })
  const oneOnOne = subs.filter((s) => s.plan === 'one_on_one')
  async function save(e) {
    e.preventDefault()
    if (f.kind === 'one_on_one' && !f.subscription_id) return toast('Choose the student', 'err')
    const row = { mentor_id: m.id, kind: f.kind, subscription_id: f.kind === 'one_on_one' ? f.subscription_id : null, title: f.title, starts_at: fromLocalInput(f.starts_at), duration_min: Number(f.duration_min) || 60, meeting_url: f.meeting_url || null, notes: f.notes || null }
    const res = item?.id ? await supabase.from('mentorship_sessions').update(row).eq('id', item.id) : await supabase.from('mentorship_sessions').insert(row)
    if (res.error) return toast(errMsg(res.error), 'err')
    toast('Session saved. Students see it in My Learning.'); onSaved()
  }
  return (
    <Modal open={!!item} onClose={onClose} title={item?.id ? 'Edit session' : 'Schedule session'}>
      <form className="form-grid" onSubmit={save}>
        <Field label="Type" full>
          <div className="seg small">
            <button type="button" className={f.kind === 'one_on_one' ? 'on' : ''} onClick={() => setF({ ...f, kind: 'one_on_one' })}>One-on-one</button>
            <button type="button" className={f.kind === 'group' ? 'on' : ''} onClick={() => setF({ ...f, kind: 'group' })}>Group (all group students)</button>
          </div>
        </Field>
        {f.kind === 'one_on_one' && <Field label="Student" full><select value={f.subscription_id} onChange={set('subscription_id')} required><option value="">Select student</option>{oneOnOne.map((s) => <option key={s.id} value={s.id}>{s.student_name} · {s.student_phone}</option>)}</select></Field>}
        <Field label="Title" full><input required value={f.title || ''} onChange={set('title')} /></Field>
        <Field label="Date & time"><input type="datetime-local" required value={f.starts_at || ''} onChange={set('starts_at')} /></Field>
        <Field label="Duration (min)"><input type="number" min={10} value={f.duration_min || 60} onChange={set('duration_min')} /></Field>
        <Field label="Meeting link" hint="Google Meet / Zoom" full><input value={f.meeting_url || ''} onChange={set('meeting_url')} placeholder="https://meet.google.com/…" /></Field>
        <Field label="Notes for students" full><textarea rows={2} value={f.notes || ''} onChange={set('notes')} /></Field>
        <button className="btn block full">Save session</button>
      </form>
    </Modal>
  )
}

function MyCourses() {
  const { user } = useAuth()
  const { data, loading } = useQuery(() => supabase.from('course_mentors').select('course_slug, courses(title, batch_start, is_active)').eq('mentor_id', user.id), [user.id])
  const [open, setOpen] = useState(null)
  if (open) return <CourseContent slug={open.course_slug} title={open.courses?.title} onBack={() => setOpen(null)} />
  if (loading) return <Spinner />
  if (!(data || []).length) return <Empty icon="play" title="No courses assigned yet">When Nextute assigns you to a course, you can upload its lectures, notes and tests here.</Empty>
  return (
    <div className="tlist">
      {data.map((c) => (
        <button key={c.course_slug} className="titem click" onClick={() => setOpen(c)}>
          <div className="ticon"><Icon name="play" /></div>
          <div className="tinfo"><b>{c.courses?.title || c.course_slug}</b><span className="muted sm">{c.courses?.batch_start ? `Starts ${c.courses.batch_start}` : ''}</span></div>
          <span className="btn sm">Manage</span>
        </button>
      ))}
    </div>
  )
}

export function MentorFields({ f, setF, admin }) {
  const { user } = useAuth()
  const [up, setUp] = useState(false)
  const set = (k) => (e) => setF({ ...f, [k]: e.target.value })
  async function photo(e) {
    const file = e.target.files?.[0]; if (!file) return
    setUp(true)
    try { const path = await uploadFile('media', user.id, file); setF({ ...f, photo_url: supabase.storage.from('media').getPublicUrl(path).data.publicUrl }) } catch (err) { toast(errMsg(err), 'err') }
    setUp(false)
  }
  return (
    <>
      <Field label="Photo" full>
        <div className="row-ic gap">
          {f.photo_url ? <img src={f.photo_url} alt="" className="m-av" style={{ width: 64, height: 64 }} /> : <div className="m-av ph" style={{ width: 64, height: 64 }}><Icon name="user" /></div>}
          <label className="btn outline sm">{up ? 'Uploading…' : 'Upload photo'}<input type="file" accept="image/*" hidden onChange={photo} /></label>
        </div>
      </Field>
      <Field label="Mentor name"><input required value={f.name || ''} onChange={set('name')} /></Field>
      <Field label="College"><input value={f.college || ''} onChange={set('college')} placeholder="IIT Patna / AIIMS Delhi" /></Field>
      <Field label="Degree / branch"><input value={f.degree || ''} onChange={set('degree')} placeholder="B.Tech CSE / MBBS" /></Field>
      <Field label="Mentor for"><select value={f.exam || 'JEE'} onChange={set('exam')}><option>JEE</option><option>NEET</option><option>Boards</option><option>Other</option></select></Field>
      <Field label="Achievement" hint="e.g. JEE Adv AIR 1203"><input value={f.achievement || ''} onChange={set('achievement')} /></Field>
      <Field label="Subjects" hint="Comma separated"><input value={f.subjects || ''} onChange={set('subjects')} /></Field>
      <Field label="Languages" hint="Comma separated"><input value={f.languages || ''} onChange={set('languages')} /></Field>
      <Field label="About the mentor" full><textarea rows={4} value={f.bio || ''} onChange={set('bio')} /></Field>
      <Field label="Highlights" hint="One per line" full><textarea rows={3} value={f.highlights || ''} onChange={set('highlights')} placeholder={'Scored 99.8 percentile in JEE Main\nMentored 100+ students'} /></Field>
      <Field label="Mentoring experience" full><textarea rows={2} value={f.experience || ''} onChange={set('experience')} /></Field>
      {admin && null}
    </>
  )
}

export const mentorToForm = (m = {}) => ({
  ...m, subjects: arrToList(m.subjects), languages: arrToList(m.languages || ['Hindi', 'English']), highlights: (m.highlights || []).join('\n'),
})
export const formToMentor = (f) => ({
  name: f.name, photo_url: f.photo_url || null, college: f.college || null, degree: f.degree || null, exam: f.exam || 'JEE',
  achievement: f.achievement || null, subjects: listToArr(f.subjects), languages: listToArr(f.languages), bio: f.bio || null,
  highlights: (f.highlights || '').split('\n').map((x) => x.trim()).filter(Boolean), experience: f.experience || null,
})

function ProfileEdit({ m, onSaved }) {
  const [f, setF] = useState(mentorToForm(m))
  const [busy, setBusy] = useState(false)
  async function save(e) {
    e.preventDefault(); setBusy(true)
    const { error } = await supabase.from('mentors').update(formToMentor(f)).eq('id', m.id)
    setBusy(false)
    if (error) return toast(errMsg(error), 'err')
    toast('Profile updated'); onSaved()
  }
  return (
    <form className="card pad-l form-grid" onSubmit={save}>
      <MentorFields f={f} setF={setF} />
      <div className="full muted sm">Prices and plans are managed by Nextute: one-on-one ₹{m.price_one_on_one}, group ₹{m.price_group} {m.duration_label}.</div>
      <button className="btn full" disabled={busy}>{busy ? 'Saving…' : 'Save profile'}</button>
    </form>
  )
}
