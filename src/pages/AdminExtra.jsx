// Admin: mentors, mentorship sales, courses (with details, mentors & content)
import { useEffect, useState } from 'react'
import { Link, errMsg, fmtDate, fmtDateTime, inr, slugify, supabase, toast, uploadFile, useAuth, useQuery } from '../lib.jsx'
import { Empty, Field, Icon, Modal, Pill, Spinner } from '../components/ui.jsx'
import { MentorFields, formToMentor, mentorToForm } from './MentorDash.jsx'
import { MentorAvatar } from './Mentors.jsx'
import CourseContent from './CourseContent.jsx'

/* ---------------- Mentors ---------------- */
export function AdminMentors() {
  const { data, loading, reload } = useQuery(() => supabase.from('mentors').select('*, mentor_logins(email)').order('sort_order').order('created_at'))
  const [edit, setEdit] = useState(null)
  async function toggle(m) { const { error } = await supabase.from('mentors').update({ is_active: !m.is_active }).eq('id', m.id); if (error) toast(errMsg(error), 'err'); else reload() }
  return (
    <div>
      <div className="toolbar"><h2 className="grow">Mentors</h2><button className="btn" onClick={() => setEdit({})}><Icon name="plus" size={18} /> Add mentor</button></div>
      {loading ? <Spinner /> : !(data || []).length ? <Empty icon="spark" title="No mentors yet">Add your first mentor; students see active mentors on the Mentorship page.</Empty> : (
        <div className="table-wrap">
          <table className="table">
            <thead><tr><th>Mentor</th><th>Plans</th><th>Login</th><th>Status</th><th /></tr></thead>
            <tbody>{data.map((m) => (
              <tr key={m.id}>
                <td><div className="row-ic gap"><MentorAvatar m={m} size={40} /><div><Link to={`/mentor/${m.slug}`}><b>{m.name}</b></Link><div className="muted sm">{[m.exam, m.college, m.achievement].filter(Boolean).join(' · ')}</div></div></div></td>
                <td className="sm">{m.offers_one_on_one && <div>1:1 {inr(m.price_one_on_one)}</div>}{m.offers_group && <div>Group {inr(m.price_group)}</div>}<div className="muted">{m.duration_label}</div></td>
                <td className="sm">{m.mentor_logins?.email || <span className="muted">–</span>}<div>{m.user_id ? <Pill tone="green">Linked</Pill> : m.mentor_logins?.email ? <Pill tone="amber">Waiting for sign-up</Pill> : null}</div></td>
                <td><button className={'btn sm ' + (m.is_active ? 'ghost' : 'danger')} onClick={() => toggle(m)}>{m.is_active ? 'Visible' : 'Hidden'}</button></td>
                <td><button className="btn ghost sm" onClick={() => setEdit(m)}><Icon name="edit" size={16} /></button></td>
              </tr>
            ))}</tbody>
          </table>
        </div>
      )}
      <MentorModal item={edit} onClose={() => setEdit(null)} onSaved={() => { setEdit(null); reload() }} />
    </div>
  )
}

function MentorModal({ item, onClose, onSaved }) {
  const [f, setF] = useState({})
  const [busy, setBusy] = useState(false)
  useEffect(() => {
    if (!item) return
    setF({ ...mentorToForm(item), price_one_on_one: item.price_one_on_one ?? 999, price_group: item.price_group ?? 349, duration_days: item.duration_days ?? 30, duration_label: item.duration_label || 'per month',
      one_on_one_sessions: item.one_on_one_sessions ?? 4, group_sessions: item.group_sessions ?? 4, group_size: item.group_size ?? 15,
      offers_one_on_one: item.offers_one_on_one ?? true, offers_group: item.offers_group ?? true, is_active: item.is_active ?? true, sort_order: item.sort_order ?? 0,
      login_email: item.mentor_logins?.email || '' })
  }, [item])
  const set = (k) => (e) => setF({ ...f, [k]: e.target.value })
  const chk = (k) => (e) => setF({ ...f, [k]: e.target.checked })
  async function save(e) {
    e.preventDefault(); setBusy(true)
    try {
      const row = { ...formToMentor(f), price_one_on_one: Number(f.price_one_on_one), price_group: Number(f.price_group), duration_days: Number(f.duration_days) || 30,
        duration_label: f.duration_label || 'per month', one_on_one_sessions: Number(f.one_on_one_sessions) || 0, group_sessions: Number(f.group_sessions) || 0,
        group_size: Number(f.group_size) || 0, offers_one_on_one: !!f.offers_one_on_one, offers_group: !!f.offers_group, is_active: !!f.is_active, sort_order: Number(f.sort_order) || 0 }
      let id = item?.id
      if (id) { const { error } = await supabase.from('mentors').update(row).eq('id', id); if (error) throw error }
      else {
        const { data, error } = await supabase.from('mentors').insert({ ...row, slug: `${slugify(f.name)}-${Math.random().toString(36).slice(2, 6)}` }).select().single()
        if (error) throw error; id = data.id
      }
      const email = (f.login_email || '').trim().toLowerCase()
      if (email) { const { error } = await supabase.from('mentor_logins').upsert({ mentor_id: id, email }); if (error) throw error }
      else if (item?.mentor_logins?.email) await supabase.from('mentor_logins').delete().eq('mentor_id', id)
      toast('Mentor saved'); onSaved()
    } catch (err) { toast(errMsg(err), 'err') }
    setBusy(false)
  }
  return (
    <Modal open={!!item} onClose={onClose} title={item?.id ? 'Edit mentor' : 'Add mentor'} wide>
      <form className="form-grid" onSubmit={save}>
        <MentorFields f={f} setF={setF} admin />
        <div className="full form-sub"><b>Plans & pricing</b></div>
        <label className="check"><input type="checkbox" checked={!!f.offers_one_on_one} onChange={chk('offers_one_on_one')} /> Offers one-on-one</label>
        <label className="check"><input type="checkbox" checked={!!f.offers_group} onChange={chk('offers_group')} /> Offers group</label>
        <Field label="One-on-one price (₹)"><input type="number" min={0} value={f.price_one_on_one ?? ''} onChange={set('price_one_on_one')} /></Field>
        <Field label="Group price (₹)"><input type="number" min={0} value={f.price_group ?? ''} onChange={set('price_group')} /></Field>
        <Field label="1:1 sessions per period"><input type="number" min={0} value={f.one_on_one_sessions ?? ''} onChange={set('one_on_one_sessions')} /></Field>
        <Field label="Group sessions per period"><input type="number" min={0} value={f.group_sessions ?? ''} onChange={set('group_sessions')} /></Field>
        <Field label="Group size (max students)"><input type="number" min={0} value={f.group_size ?? ''} onChange={set('group_size')} /></Field>
        <Field label="Duration (days)" hint="How long one payment lasts"><input type="number" min={1} value={f.duration_days ?? ''} onChange={set('duration_days')} /></Field>
        <Field label="Duration label" hint="Shown next to price"><input value={f.duration_label || ''} onChange={set('duration_label')} /></Field>
        <Field label="Display order" hint="Lower shows first"><input type="number" value={f.sort_order ?? 0} onChange={set('sort_order')} /></Field>
        <div className="full form-sub"><b>Mentor login</b></div>
        <Field label="Mentor's login email" hint="When the mentor signs up or logs in with this email, they get the mentor dashboard" full><input type="email" value={f.login_email || ''} onChange={set('login_email')} /></Field>
        <label className="check full"><input type="checkbox" checked={!!f.is_active} onChange={chk('is_active')} /> Visible to students</label>
        <button className="btn block full" disabled={busy}>{busy ? 'Saving…' : 'Save mentor'}</button>
      </form>
    </Modal>
  )
}

/* ---------------- Mentorship sales ---------------- */
export function AdminMentorSales() {
  const [status, setStatus] = useState('active')
  const { data, loading, reload } = useQuery(() => {
    let q = supabase.from('mentorship_subscriptions').select('*, mentors(name)').order('created_at', { ascending: false }).limit(300)
    if (status !== 'all') q = q.eq('status', status)
    return q
  }, [status])
  async function upd(s, patch) { const { error } = await supabase.from('mentorship_subscriptions').update(patch).eq('id', s.id); if (error) toast(errMsg(error), 'err'); else reload() }
  const revenue = (data || []).filter((s) => ['active', 'expired'].includes(s.status)).reduce((a, s) => a + s.amount, 0)
  return (
    <div>
      <div className="toolbar">
        <div className="seg small">{['active', 'expired', 'created', 'cancelled', 'all'].map((k) => <button key={k} className={status === k ? 'on' : ''} onClick={() => setStatus(k)}>{k === 'created' ? 'Unpaid' : k[0].toUpperCase() + k.slice(1)}</button>)}</div>
        {revenue > 0 && <span className="muted sm">Revenue in view: <b>{inr(revenue)}</b></span>}
      </div>
      {loading ? <Spinner /> : !(data || []).length ? <Empty icon="spark" title="No mentorship purchases here" /> : (
        <div className="table-wrap">
          <table className="table">
            <thead><tr><th>Student</th><th>Mentor & plan</th><th>Paid</th><th>Valid</th><th>Status</th></tr></thead>
            <tbody>{data.map((s) => (
              <tr key={s.id}>
                <td><b>{s.student_name}</b><div className="sm"><a href={`tel:${s.student_phone}`}>{s.student_phone}</a></div><div className="muted sm">{s.student_email}{s.goal ? ` · “${s.goal}”` : ''}</div></td>
                <td>{s.mentors?.name}<div><Pill tone={s.plan === 'group' ? 'teal' : 'green'}>{s.plan === 'group' ? 'Group' : 'One-on-one'}</Pill></div></td>
                <td className="sm"><b>{inr(s.amount)}</b><div className="muted">{fmtDateTime(s.created_at)}</div><div className="muted">{s.razorpay_payment_id}</div></td>
                <td className="sm">{s.starts_at ? `${fmtDate(s.starts_at)} – ${fmtDate(s.ends_at)}` : '–'}</td>
                <td><select value={s.status} onChange={(e) => upd(s, { status: e.target.value })}>{['created', 'active', 'expired', 'cancelled', 'failed'].map((x) => <option key={x}>{x}</option>)}</select></td>
              </tr>
            ))}</tbody>
          </table>
        </div>
      )}
    </div>
  )
}

/* ---------------- Courses ---------------- */
export function AdminCourses() {
  const { data, loading, reload } = useQuery(() => supabase.from('courses').select('*').order('created_at', { ascending: false }))
  const enr = useQuery(() => supabase.from('course_enrollments').select('course_slug,amount').eq('status', 'paid'))
  const [edit, setEdit] = useState(null)
  const [content, setContent] = useState(null)
  if (content) return <CourseContent slug={content.slug} title={content.title} onBack={() => setContent(null)} />
  const stats = {}
  for (const e of enr.data || []) { stats[e.course_slug] = stats[e.course_slug] || { n: 0, rev: 0 }; stats[e.course_slug].n++; stats[e.course_slug].rev += e.amount }
  return (
    <div>
      <div className="toolbar"><h2 className="grow">Courses</h2><button className="btn" onClick={() => setEdit({})}><Icon name="plus" size={18} /> New course</button></div>
      {loading ? <Spinner /> : !(data || []).length ? <Empty icon="play" title="No courses" /> : (
        <div className="table-wrap">
          <table className="table">
            <thead><tr><th>Course</th><th>Price</th><th>Enrolled</th><th>Status</th><th /></tr></thead>
            <tbody>{data.map((c) => (
              <tr key={c.slug}>
                <td><Link to={`/course/${c.slug}`}><b>{c.title}</b></Link><div className="muted sm">{[c.exam, c.batch_start && `starts ${c.batch_start}`, c.mentor_name].filter(Boolean).join(' · ')}</div></td>
                <td>{inr(c.price)}{c.original_price > c.price && <div className="muted sm"><s>{inr(c.original_price)}</s></div>}</td>
                <td className="sm"><b>{stats[c.slug]?.n || 0}</b><div className="muted">{inr(stats[c.slug]?.rev || 0)}</div></td>
                <td><Pill tone={c.is_active ? 'green' : ''}>{c.is_active ? 'Active' : 'Hidden'}</Pill></td>
                <td className="nowrap"><button className="btn ghost sm" onClick={() => setContent(c)}>Content</button><button className="btn ghost sm" onClick={() => setEdit(c)}><Icon name="edit" size={16} /></button></td>
              </tr>
            ))}</tbody>
          </table>
        </div>
      )}
      <CourseModal course={edit} onClose={() => setEdit(null)} onSaved={() => { setEdit(null); reload() }} />
    </div>
  )
}

function CourseModal({ course, onClose, onSaved }) {
  const { user } = useAuth()
  const [f, setF] = useState({})
  const [assigned, setAssigned] = useState([])
  const [busy, setBusy] = useState(false)
  const [up, setUp] = useState(false)
  const mentors = useQuery(() => supabase.from('mentors').select('id,name,user_id,photo_url').not('user_id', 'is', null).order('name'))
  useEffect(() => {
    if (!course) return
    setF({ title: course.title || '', slug: course.slug || '', price: course.price ?? '', original_price: course.original_price ?? '', mentor_name: course.mentor_name || '', mentor_photo: course.mentor_photo || '',
      batch_start: course.batch_start || '', duration_label: course.duration_label || '', exam: course.exam || '', language: course.language || '', cover_image: course.cover_image || '',
      description: course.description || '', highlights: (course.highlights || []).join('\n'), is_active: course.is_active ?? true })
    if (course.slug) supabase.from('course_mentors').select('mentor_id').eq('course_slug', course.slug).then(({ data }) => setAssigned((data || []).map((x) => x.mentor_id)))
    else setAssigned([])
  }, [course])
  const set = (k) => (e) => setF({ ...f, [k]: e.target.value })
  async function cover(e) {
    const file = e.target.files?.[0]; if (!file) return
    setUp(true)
    try { const path = await uploadFile('media', user.id, file); setF({ ...f, cover_image: supabase.storage.from('media').getPublicUrl(path).data.publicUrl }) } catch (err) { toast(errMsg(err), 'err') }
    setUp(false)
  }
  async function save(e) {
    e.preventDefault(); setBusy(true)
    try {
      const row = { title: f.title, price: Number(f.price), original_price: f.original_price === '' ? null : Number(f.original_price), mentor_name: f.mentor_name || null, mentor_photo: f.mentor_photo || null,
        batch_start: f.batch_start || null, duration_label: f.duration_label || null, exam: f.exam || null, language: f.language || null, cover_image: f.cover_image || null,
        description: f.description || null, highlights: (f.highlights || '').split('\n').map((x) => x.trim()).filter(Boolean), is_active: !!f.is_active }
      let slug = course?.slug
      if (slug) { const { error } = await supabase.from('courses').update(row).eq('slug', slug); if (error) throw error }
      else { slug = f.slug || slugify(f.title); const { error } = await supabase.from('courses').insert({ ...row, slug }); if (error) throw error }
      const { data: cur } = await supabase.from('course_mentors').select('mentor_id').eq('course_slug', slug)
      const have = (cur || []).map((x) => x.mentor_id)
      const add = assigned.filter((x) => !have.includes(x)); const rem = have.filter((x) => !assigned.includes(x))
      if (add.length) { const { error } = await supabase.from('course_mentors').insert(add.map((mentor_id) => ({ course_slug: slug, mentor_id }))); if (error) throw error }
      for (const r of rem) await supabase.from('course_mentors').delete().eq('course_slug', slug).eq('mentor_id', r)
      toast('Course saved'); onSaved()
    } catch (err) { toast(errMsg(err), 'err') }
    setBusy(false)
  }
  return (
    <Modal open={!!course} onClose={onClose} title={course?.slug ? 'Edit course' : 'New course'} wide>
      <form className="form-grid" onSubmit={save}>
        <Field label="Title" full><input required value={f.title || ''} onChange={set('title')} /></Field>
        {!course?.slug && <Field label="URL slug" hint="Auto from title if blank" full><input value={f.slug || ''} onChange={set('slug')} /></Field>}
        <Field label="Price (₹)"><input required type="number" min={0} value={f.price} onChange={set('price')} /></Field>
        <Field label="Original price (₹)" hint="Shown struck-through"><input type="number" min={0} value={f.original_price} onChange={set('original_price')} /></Field>
        <Field label="Exam"><input value={f.exam || ''} onChange={set('exam')} placeholder="NDA / JEE / NEET" /></Field>
        <Field label="Batch starts"><input value={f.batch_start || ''} onChange={set('batch_start')} placeholder="April 2027" /></Field>
        <Field label="Duration"><input value={f.duration_label || ''} onChange={set('duration_label')} placeholder="6 months" /></Field>
        <Field label="Language"><input value={f.language || ''} onChange={set('language')} placeholder="Hinglish" /></Field>
        <Field label="Mentor name (shown on course)"><input value={f.mentor_name || ''} onChange={set('mentor_name')} /></Field>
        <Field label="Mentor photo URL"><input value={f.mentor_photo || ''} onChange={set('mentor_photo')} /></Field>
        <Field label="Cover image" full>
          <div className="row-ic gap wrap">{f.cover_image && <img src={f.cover_image} alt="" className="cover-prev" />}<label className="btn outline sm">{up ? 'Uploading…' : 'Upload cover'}<input type="file" accept="image/*" hidden onChange={cover} /></label></div>
        </Field>
        <Field label="Description" full><textarea rows={4} value={f.description || ''} onChange={set('description')} /></Field>
        <Field label="What students get" hint="One per line" full><textarea rows={3} value={f.highlights || ''} onChange={set('highlights')} /></Field>
        <div className="full"><span className="lbl">Mentors who manage this course's content</span>
          {(mentors.data || []).length === 0 ? <p className="muted sm">No mentor accounts linked yet. Add a mentor with a login email, then ask them to sign up.</p> : (
            <div className="chips mt-s">{mentors.data.map((m) => <button type="button" key={m.id} className={'chip-btn' + (assigned.includes(m.user_id) ? ' on' : '')} onClick={() => setAssigned(assigned.includes(m.user_id) ? assigned.filter((x) => x !== m.user_id) : [...assigned, m.user_id])}>{m.name}</button>)}</div>
          )}
        </div>
        <label className="check full"><input type="checkbox" checked={!!f.is_active} onChange={(e) => setF({ ...f, is_active: e.target.checked })} /> Visible to students</label>
        <button className="btn block full" disabled={busy || up}>{busy ? 'Saving…' : 'Save course'}</button>
      </form>
    </Modal>
  )
}
