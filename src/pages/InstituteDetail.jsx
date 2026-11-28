import { useEffect, useState } from 'react'
import { Link, errMsg, fmtDate, go, inr, supabase, toast, useAuth, useQuery, youtubeId } from '../lib.jsx'
import { Empty, Field, Icon, Modal, Pill, Spinner, Stars } from '../components/ui.jsx'

function JsonList({ items }) {
  if (!Array.isArray(items) || items.length === 0) return null
  return (
    <div className="jlist">
      {items.map((it, k) => {
        if (it == null) return null
        if (typeof it !== 'object') return <div key={k} className="jitem"><b>{String(it)}</b></div>
        const entries = Object.entries(it).filter(([, v]) => v !== null && v !== '' && typeof v !== 'object')
        const titleKey = ['name', 'title', 'student', 'batch', 'label'].find((x) => it[x]) || entries[0]?.[0]
        const img = it.photo || it.image || it.avatar
        return (
          <div key={k} className="jitem">
            {img && <img src={img} alt="" />}
            <div>
              <b>{titleKey ? String(it[titleKey]) : ''}</b>
              {entries.filter(([key]) => key !== titleKey && !['photo', 'image', 'avatar', 'id'].includes(key)).map(([key, v]) => (
                <div key={key} className="sm muted">{key.replace(/_/g, ' ')}: {String(v)}</div>
              ))}
            </div>
          </div>
        )
      })}
    </div>
  )
}

export default function InstituteDetail({ slug }) {
  const { user, profile, role } = useAuth()
  // Logged-out visitors can only read public listing columns (contact details need an account)
  const cols = user ? '*' : 'id,slug,name,tagline,area,city,cover_image,exams,subjects,classes,boards,course_types,mode,fee_min,fee_max,facilities,batch_size,established_year,gender,photos,rating,review_count,is_verified,is_featured,status'
  const { data: inst, loading, error } = useQuery(() => supabase.from('institutes').select(cols).eq('slug', slug).maybeSingle(), [slug, !!user])
  const reviews = useQuery(() => inst ? supabase.from('reviews').select('*').eq('institute_id', inst.id).order('created_at', { ascending: false }) : Promise.resolve({ data: [] }), [inst?.id])
  const [member, setMember] = useState(undefined)
  const [saved, setSaved] = useState(false)
  const [modal, setModal] = useState(null)

  useEffect(() => { if (inst?.id) supabase.rpc('increment_views', { iid: inst.id }) }, [inst?.id])
  useEffect(() => {
    if (!inst?.id || !user) { setMember(null); return }
    supabase.from('institute_members').select('*').eq('institute_id', inst.id).eq('student_id', user.id).maybeSingle().then(({ data }) => setMember(data || null))
    supabase.from('shortlists').select('institute_id').eq('institute_id', inst.id).eq('student_id', user.id).maybeSingle().then(({ data }) => setSaved(!!data))
  }, [inst?.id, user])

  if (loading) return <Spinner />
  if (error || !inst) return <div className="container narrow"><Empty icon="search" title="Institute not found" action={<Link className="btn" to="/explore">Explore institutes</Link>} /></div>

  const needLogin = () => { go('/login?next=' + encodeURIComponent('/institute/' + slug)); return true }
  const isStudentish = !role || role === 'student' || role === 'mentor'
  const myReview = (reviews.data || []).find((r) => r.student_id === user?.id)

  async function toggleSave() {
    if (!user) return needLogin()
    if (saved) await supabase.from('shortlists').delete().eq('institute_id', inst.id).eq('student_id', user.id)
    else await supabase.from('shortlists').insert({ institute_id: inst.id, student_id: user.id })
    setSaved(!saved); toast(saved ? 'Removed from shortlist' : 'Saved to your shortlist')
  }

  const wa = (inst.whatsapp || inst.phone || '').replace(/\D/g, '')
  const demos = Array.isArray(inst.demo_videos) ? inst.demo_videos : []

  return (
    <div className="container">
      <div className="detail-hero">
        <div className="detail-cover">
          {inst.cover_image ? <img src={inst.cover_image} alt="" /> : <div className="icard-ph big">{inst.name.split(/\s+/).map((w) => w[0]).slice(0, 2).join('')}</div>}
        </div>
        <div className="detail-info">
          <div className="row-ic gap">
            {inst.is_verified && <Pill tone="green"><Icon name="check" size={12} stroke={3} /> Verified</Pill>}
            {inst.is_featured && <Pill tone="amber">Featured</Pill>}
            <Pill>{inst.mode}</Pill>
          </div>
          <h1>{inst.name}</h1>
          {inst.tagline && <p className="lead">{inst.tagline}</p>}
          <p className="row-ic muted"><Icon name="pin" size={16} />{[inst.address, inst.area, inst.city, inst.pincode].filter(Boolean).join(', ')}</p>
          <p className="row-ic">{inst.review_count > 0 ? <><Stars value={inst.rating} /> <b>{Number(inst.rating).toFixed(1)}</b><span className="muted">({inst.review_count} reviews)</span></> : <span className="muted">No reviews yet</span>}</p>
          <div className="actions">
            {isStudentish && (
              member?.status === 'approved' ? <Link className="btn" to={`/classroom/${inst.id}`}><Icon name="book" size={18} /> Open classroom</Link>
                : member?.status === 'pending' ? <button className="btn" disabled>Join request sent</button>
                  : <button className="btn" onClick={() => (user ? setModal('join') : needLogin())}><Icon name="users" size={18} /> {member?.status === 'rejected' ? 'Request again' : 'Join as student'}</button>
            )}
            {isStudentish && <button className="btn outline" onClick={() => (user ? setModal('enquire') : needLogin())}><Icon name="mail" size={18} /> Enquire</button>}
            {isStudentish && <button className={'btn ghost' + (saved ? ' saved' : '')} onClick={toggleSave} aria-pressed={saved}><Icon name="heart" size={18} fill={saved ? 'currentColor' : 'none'} /> {saved ? 'Saved' : 'Save'}</button>}
            {inst.phone && <a className="btn ghost" href={`tel:${inst.phone}`}><Icon name="phone" size={18} /> Call</a>}
            {wa && <a className="btn ghost" href={`https://wa.me/91${wa.slice(-10)}`} target="_blank" rel="noreferrer">WhatsApp</a>}
          </div>
        </div>
      </div>

      <div className="detail-grid">
        <div className="stack-lg">
          {!user && (
            <div className="banner" style={{ marginTop: 0 }}>
              <div><h3>See full details</h3><p className="muted">Log in free to see the address, contact number, faculty, batches, timings and reviews.</p></div>
              <Link to={`/login?next=/institute/${slug}`} className="btn">Log in</Link>
            </div>
          )}
          {inst.description && <section className="card pad"><h2>About</h2><p className="pre">{inst.description}</p></section>}

          <section className="card pad">
            <h2>Courses & classes</h2>
            <div className="kv">
              {inst.exams?.length > 0 && <div><span>Exams</span><div className="chips">{inst.exams.map((x) => <Pill key={x} tone="teal">{x}</Pill>)}</div></div>}
              {inst.classes?.length > 0 && <div><span>Classes</span><div className="chips">{inst.classes.map((x) => <Pill key={x}>{x}</Pill>)}</div></div>}
              {inst.subjects?.length > 0 && <div><span>Subjects</span><div className="chips">{inst.subjects.map((x) => <Pill key={x}>{x}</Pill>)}</div></div>}
              {inst.boards?.length > 0 && <div><span>Boards</span><div className="chips">{inst.boards.map((x) => <Pill key={x}>{x}</Pill>)}</div></div>}
              {inst.course_types?.length > 0 && <div><span>Course types</span><div className="chips">{inst.course_types.map((x) => <Pill key={x}>{x}</Pill>)}</div></div>}
            </div>
          </section>

          {Array.isArray(inst.batches) && inst.batches.length > 0 && <section className="card pad"><h2>Batches</h2><JsonList items={inst.batches} /></section>}
          {Array.isArray(inst.faculty) && inst.faculty.length > 0 && <section className="card pad"><h2>Faculty</h2><JsonList items={inst.faculty} /></section>}
          {Array.isArray(inst.results) && inst.results.length > 0 && <section className="card pad"><h2>Results</h2><JsonList items={inst.results} /></section>}

          {demos.length > 0 && (
            <section className="card pad"><h2>Demo classes</h2>
              <div className="video-grid">
                {demos.map((d, k) => {
                  const url = typeof d === 'string' ? d : d.url || d.youtube || d.link
                  const id = youtubeId(url)
                  return id ? <div key={k} className="video"><iframe src={`https://www.youtube.com/embed/${id}`} title={d.title || 'Demo'} allowFullScreen loading="lazy" /></div>
                    : url ? <a key={k} href={url} target="_blank" rel="noreferrer" className="btn ghost sm">{d.title || 'Watch demo'}</a> : null
                })}
              </div>
            </section>
          )}

          {inst.photos?.length > 0 && <section className="card pad"><h2>Photos</h2><div className="photos">{inst.photos.map((p) => <img key={p} src={p} alt="" loading="lazy" />)}</div></section>}

          <section className="card pad">
            <div className="section-head"><h2>Reviews</h2>
              {isStudentish && <button className="btn sm outline" onClick={() => (user ? setModal('review') : needLogin())}>{myReview ? 'Edit your review' : 'Write a review'}</button>}
            </div>
            {(reviews.data || []).length === 0 ? <p className="muted">Be the first to review {inst.name}.</p> : (
              <div className="reviews">
                {reviews.data.map((r) => (
                  <div key={r.id} className="review">
                    <div className="row-ic gap"><span className="avatar sm">{(r.student_name || 'S')[0]}</span><b>{r.student_name || 'Student'}</b><Stars value={r.rating} /><span className="muted sm">{fmtDate(r.created_at)}</span></div>
                    {r.comment && <p>{r.comment}</p>}
                  </div>
                ))}
              </div>
            )}
          </section>
        </div>

        <aside className="stack-lg">
          <section className="card pad">
            <h3>Fees</h3>
            {inst.fee_min ? <p className="big-num">{inr(inst.fee_min)}{inst.fee_max && inst.fee_max !== inst.fee_min ? ` – ${inr(inst.fee_max)}` : ''}</p> : <p className="muted">Contact institute</p>}
            {inst.fee_note && <p className="sm muted">{inst.fee_note}</p>}
            {inst.scholarship && <p className="sm"><b>Scholarship:</b> {inst.scholarship}</p>}
          </section>
          <section className="card pad kv-side">
            {inst.timings && <div><span>Timings</span><b>{inst.timings}</b></div>}
            {inst.batch_size && <div><span>Batch size</span><b>{inst.batch_size} students</b></div>}
            {inst.established_year && <div><span>Established</span><b>{inst.established_year}</b></div>}
            {inst.gender && <div><span>For</span><b>{inst.gender}</b></div>}
            {inst.contact_name && <div><span>Contact</span><b>{inst.contact_name}</b></div>}
            {inst.website && <div><span>Website</span><a href={inst.website} target="_blank" rel="noreferrer">{inst.website.replace(/^https?:\/\//, '')}</a></div>}
          </section>
          {inst.facilities?.length > 0 && <section className="card pad"><h3>Facilities</h3><div className="chips">{inst.facilities.map((x) => <Pill key={x}>{x}</Pill>)}</div></section>}
          {inst.map_url && <a className="btn outline block" href={inst.map_url} target="_blank" rel="noreferrer"><Icon name="pin" size={18} /> Open in Maps</a>}
        </aside>
      </div>

      <JoinModal open={modal === 'join'} onClose={() => setModal(null)} inst={inst} onDone={(m) => { setMember(m); setModal(null) }} />
      <EnquireModal open={modal === 'enquire'} onClose={() => setModal(null)} inst={inst} profile={profile} />
      <ReviewModal open={modal === 'review'} onClose={() => setModal(null)} inst={inst} profile={profile} existing={myReview} onDone={() => { setModal(null); reviews.reload() }} />
    </div>
  )
}

function JoinModal({ open, onClose, inst, onDone }) {
  const [msg, setMsg] = useState('')
  const [busy, setBusy] = useState(false)
  async function join() {
    setBusy(true)
    const { data: { user } } = await supabase.auth.getUser()
    await supabase.from('institute_members').delete().eq('institute_id', inst.id).eq('student_id', user.id).eq('status', 'rejected')
    const { data, error } = await supabase.from('institute_members').insert({ institute_id: inst.id, message: msg || null }).select().single()
    setBusy(false)
    if (error) return toast(errMsg(error), 'err')
    toast('Request sent! The institute will approve you shortly.'); onDone(data)
  }
  return (
    <Modal open={open} onClose={onClose} title={`Join ${inst.name}`}>
      <p className="muted">Already studying here? Send a join request. Once the institute approves, you'll get their lectures, notes, lecture planner and tests in My Learning.</p>
      <Field label="Message (optional)" hint="e.g. your batch or roll number"><textarea rows={3} value={msg} onChange={(e) => setMsg(e.target.value)} /></Field>
      <button className="btn block" onClick={join} disabled={busy}>{busy ? 'Sending…' : 'Send join request'}</button>
    </Modal>
  )
}

function EnquireModal({ open, onClose, inst, profile }) {
  const [f, setF] = useState({})
  const [busy, setBusy] = useState(false)
  useEffect(() => { if (open) setF({ student_name: profile?.full_name || '', student_phone: profile?.phone || '', student_email: profile?.email || '', class_level: profile?.class_level || '', exam_interest: '', preferred_batch: '', message: '' }) }, [open, profile])
  const set = (k) => (e) => setF({ ...f, [k]: e.target.value })
  async function send(e) {
    e.preventDefault(); setBusy(true)
    const { data: { user } } = await supabase.auth.getUser()
    const { error } = await supabase.from('queries').insert({ ...f, institute_id: inst.id, student_id: user.id })
    setBusy(false)
    if (error) return toast(errMsg(error), 'err')
    toast('Enquiry sent. The institute will contact you soon.'); onClose()
  }
  return (
    <Modal open={open} onClose={onClose} title={`Enquire at ${inst.name}`}>
      <form className="form-grid" onSubmit={send}>
        <Field label="Name"><input required value={f.student_name || ''} onChange={set('student_name')} /></Field>
        <Field label="Phone"><input required value={f.student_phone || ''} onChange={set('student_phone')} /></Field>
        <Field label="Email"><input type="email" value={f.student_email || ''} onChange={set('student_email')} /></Field>
        <Field label="Class"><input value={f.class_level || ''} onChange={set('class_level')} /></Field>
        <Field label="Exam interest"><input value={f.exam_interest || ''} onChange={set('exam_interest')} placeholder="JEE / NEET / Boards…" /></Field>
        <Field label="Preferred batch"><input value={f.preferred_batch || ''} onChange={set('preferred_batch')} placeholder="Morning / Evening…" /></Field>
        <Field label="Message" full><textarea rows={3} value={f.message || ''} onChange={set('message')} /></Field>
        <button className="btn block full" disabled={busy}>{busy ? 'Sending…' : 'Send enquiry'}</button>
      </form>
    </Modal>
  )
}

function ReviewModal({ open, onClose, inst, profile, existing, onDone }) {
  const [rating, setRating] = useState(5)
  const [comment, setComment] = useState('')
  useEffect(() => { if (open) { setRating(existing?.rating || 5); setComment(existing?.comment || '') } }, [open, existing])
  async function save() {
    const { data: { user } } = await supabase.auth.getUser()
    const res = existing
      ? await supabase.from('reviews').update({ rating, comment }).eq('id', existing.id)
      : await supabase.from('reviews').insert({ institute_id: inst.id, student_id: user.id, student_name: profile?.full_name, rating, comment })
    if (res.error) return toast(errMsg(res.error), 'err')
    toast('Thanks for your review!'); onDone()
  }
  return (
    <Modal open={open} onClose={onClose} title="Your review">
      <div className="rate-pick">
        {[1, 2, 3, 4, 5].map((i) => <button key={i} type="button" onClick={() => setRating(i)} aria-label={`${i} stars`} className={i <= rating ? 'on' : ''}><Icon name="star" size={30} fill={i <= rating ? 'currentColor' : 'none'} /></button>)}
      </div>
      <Field label="What was your experience?"><textarea rows={4} value={comment} onChange={(e) => setComment(e.target.value)} /></Field>
      <button className="btn block" onClick={save}>Submit review</button>
    </Modal>
  )
}
