import { useEffect, useState } from 'react'
import { Link, bytes, errMsg, fmtDate, fmtDateTime, fromLocalInput, supabase, toLocalInput, toast, uploadFile, useAuth, useQuery } from '../lib.jsx'
import { Confirm, Empty, Field, Icon, Modal, PageHead, Pill, Spinner, Tabs } from '../components/ui.jsx'
import ListingForm from './ListingForm.jsx'
import { NotesList, PlannerList, VideoList } from './Classroom.jsx'
import DashTests from './DashTests.jsx'

export default function Dashboard({ instituteId }) {
  const { user, role } = useAuth()
  const mine = useQuery(() => instituteId && role === 'admin'
    ? supabase.from('institutes').select('*').eq('id', instituteId)
    : supabase.from('institutes').select('*').eq('owner_id', user.id).order('created_at'), [user.id, instituteId])
  const [sel, setSel] = useState(null)
  const [tab, setTab] = useState('overview')
  const [creating, setCreating] = useState(false)

  useEffect(() => {
    const list = mine.data || []
    if (list.length && (!sel || !list.find((x) => x.id === sel))) setSel(instituteId && list.find((x) => x.id === instituteId) ? instituteId : list[0].id)
  }, [mine.data]) // eslint-disable-line

  if (mine.loading) return <Spinner />
  const list = mine.data || []
  const inst = list.find((x) => x.id === sel)

  if (!list.length || creating) {
    return (
      <div className="container narrow-l">
        <PageHead title="List your institute" sub="Free listing on Nextute. Fill in the details students look for – our team reviews it within 24 hours." back={creating ? '/dashboard' : null} />
        <ListingForm onSaved={(row) => { setCreating(false); mine.reload(); setSel(row.id); setTab('overview') }} />
      </div>
    )
  }
  if (!inst) return <Spinner />

  return (
    <div className="container">
      <div className="dash-head">
        <div className="row-ic gap">
          <div className="mav lg">{inst.cover_image ? <img src={inst.cover_image} alt="" /> : inst.name[0]}</div>
          <div>
            <h1>{inst.name}</h1>
            <div className="row-ic gap wrap">
              <Pill tone={inst.status === 'approved' ? 'green' : inst.status === 'pending' ? 'amber' : 'red'}>{inst.status === 'approved' ? 'Live on Nextute' : inst.status === 'pending' ? 'Under review' : 'Changes needed'}</Pill>
              <span className="muted sm">{inst.area}, {inst.city}</span>
              {inst.status === 'approved' && <Link to={`/institute/${inst.slug}`} className="sm">View public page</Link>}
            </div>
          </div>
        </div>
        <div className="row-ic gap">
          {list.length > 1 && <select value={sel} onChange={(e) => setSel(e.target.value)} aria-label="Choose institute">{list.map((x) => <option key={x.id} value={x.id}>{x.name}</option>)}</select>}
          {role !== 'admin' && <button className="btn ghost sm" onClick={() => setCreating(true)}><Icon name="plus" size={16} /> Add branch</button>}
        </div>
      </div>
      {inst.status === 'rejected' && <div className="alert err">Your listing needs changes{inst.rejection_reason ? `: ${inst.rejection_reason}` : '.'} Edit it under “Listing” to re-submit.</div>}
      {inst.status === 'pending' && <div className="alert">Your listing is under review. You can already add lectures, notes, planner and tests – students can join once it's live.</div>}

      <Tabs value={tab} onChange={setTab} tabs={[
        { id: 'overview', label: 'Overview', icon: 'chart' }, { id: 'students', label: 'Students', icon: 'users' },
        { id: 'planner', label: 'Planner', icon: 'cal' }, { id: 'lectures', label: 'Lectures', icon: 'play' },
        { id: 'notes', label: 'Notes', icon: 'file' }, { id: 'tests', label: 'Tests', icon: 'test' },
        { id: 'enquiries', label: 'Enquiries', icon: 'inbox' }, { id: 'listing', label: 'Listing', icon: 'edit' }]} />

      {tab === 'overview' && <Overview inst={inst} goTab={setTab} />}
      {tab === 'students' && <Students inst={inst} />}
      {tab === 'planner' && <Planner inst={inst} />}
      {tab === 'lectures' && <Lectures inst={inst} />}
      {tab === 'notes' && <Notes inst={inst} />}
      {tab === 'tests' && <DashTests inst={inst} />}
      {tab === 'enquiries' && <Enquiries inst={inst} />}
      {tab === 'listing' && <ListingForm inst={inst} onSaved={() => mine.reload()} />}
    </div>
  )
}

/* ---------------- Overview ---------------- */
function Overview({ inst, goTab }) {
  const c = useQuery(async () => {
    const id = inst.id
    const count = (t, f = (q) => q) => f(supabase.from(t).select('*', { count: 'exact', head: true }).eq('institute_id', id)).then((r) => r.count || 0)
    const [students, pending, lectures, notes, tests, enquiries] = await Promise.all([
      count('institute_members', (q) => q.eq('status', 'approved')), count('institute_members', (q) => q.eq('status', 'pending')),
      count('inst_lectures'), count('inst_notes'), count('inst_tests'), count('queries', (q) => q.eq('status', 'new'))])
    const start = new Date(); start.setHours(0, 0, 0, 0); const end = new Date(start); end.setDate(end.getDate() + 1)
    const today = (await supabase.from('inst_planner').select('*').eq('institute_id', id).gte('starts_at', start.toISOString()).lt('starts_at', end.toISOString()).order('starts_at')).data || []
    return { data: { students, pending, lectures, notes, tests, enquiries, today } }
  }, [inst.id])
  if (c.loading) return <Spinner />
  const d = c.data
  const share = `${window.location.origin}/#/institute/${inst.slug}`
  return (
    <div className="stack-lg">
      <div className="stats">
        <button className="stat" onClick={() => goTab('students')}><span>Students</span><b>{d.students}</b>{d.pending > 0 && <em>{d.pending} pending</em>}</button>
        <button className="stat" onClick={() => goTab('lectures')}><span>Lectures</span><b>{d.lectures}</b></button>
        <button className="stat" onClick={() => goTab('notes')}><span>Notes</span><b>{d.notes}</b></button>
        <button className="stat" onClick={() => goTab('tests')}><span>Tests</span><b>{d.tests}</b></button>
        <button className="stat" onClick={() => goTab('enquiries')}><span>New enquiries</span><b>{d.enquiries}</b></button>
        <div className="stat"><span>Profile views</span><b>{inst.views || 0}</b></div>
      </div>
      <div className="grid2-l">
        <section className="card pad">
          <div className="section-head"><h3>Today's lectures</h3><button className="linkbtn" onClick={() => goTab('planner')}>Open planner</button></div>
          {d.today.length === 0 ? <p className="muted">Nothing planned for today.</p> : d.today.map((x) => (
            <div key={x.id} className="row-line"><div><b>{x.title}</b><div className="muted sm">{[x.subject, x.batch, x.teacher].filter(Boolean).join(' · ')}</div></div><b>{new Date(x.starts_at).toLocaleTimeString('en-IN', { hour: 'numeric', minute: '2-digit' })}</b></div>
          ))}
        </section>
        <section className="card pad">
          <h3>Invite your students</h3>
          <p className="muted sm">Share this link. Students sign up, tap “Join as student”, and you approve them under Students.</p>
          <div className="copy-row"><input readOnly value={share} onFocus={(e) => e.target.select()} /><button className="btn sm" onClick={() => { navigator.clipboard?.writeText(share); toast('Link copied') }}>Copy</button></div>
          <a className="btn ghost sm mt-s" href={`https://wa.me/?text=${encodeURIComponent(`Join ${inst.name} on Nextute to get lectures, notes, planner and tests: ${share}`)}`} target="_blank" rel="noreferrer">Share on WhatsApp</a>
        </section>
      </div>
    </div>
  )
}

/* ---------------- Students ---------------- */
function Students({ inst }) {
  const { data, loading, reload } = useQuery(() => supabase.from('institute_members').select('*').eq('institute_id', inst.id).order('created_at', { ascending: false }), [inst.id])
  const [filter, setFilter] = useState('all')
  const [q, setQ] = useState('')
  if (loading) return <Spinner />
  const all = data || []
  const pending = all.filter((m) => m.status === 'pending')
  const list = all.filter((m) => (filter === 'all' ? m.status !== 'rejected' : m.status === filter))
    .filter((m) => !q || `${m.student_name} ${m.student_phone} ${m.student_email} ${m.batch}`.toLowerCase().includes(q.toLowerCase()))
  const batches = [...new Set(all.map((m) => m.batch).filter(Boolean))]

  async function upd(m, patch) {
    const { error } = await supabase.from('institute_members').update(patch).eq('id', m.id)
    if (error) return toast(errMsg(error), 'err')
    reload()
  }
  async function remove(m) {
    const { error } = await supabase.from('institute_members').delete().eq('id', m.id)
    if (error) return toast(errMsg(error), 'err')
    toast('Student removed'); reload()
  }
  async function approveAll() {
    const { error } = await supabase.from('institute_members').update({ status: 'approved' }).eq('institute_id', inst.id).eq('status', 'pending')
    if (error) return toast(errMsg(error), 'err')
    toast(`${pending.length} students approved`); reload()
  }
  function exportCsv() {
    const rows = [['Name', 'Phone', 'Email', 'Class', 'Batch', 'Status', 'Joined'], ...all.map((m) => [m.student_name, m.student_phone, m.student_email, m.class_level, m.batch, m.status, fmtDate(m.created_at)])]
    const csv = rows.map((r) => r.map((x) => `"${(x ?? '').toString().replace(/"/g, '""')}"`).join(',')).join('\n')
    const a = document.createElement('a'); a.href = URL.createObjectURL(new Blob([csv], { type: 'text/csv' })); a.download = `${inst.name}-students.csv`; a.click()
  }

  return (
    <div>
      <div className="toolbar">
        <div className="seg small">
          {[['all', 'All'], ['pending', `Requests (${pending.length})`], ['approved', 'Approved'], ['rejected', 'Rejected']].map(([k, l]) => <button key={k} className={filter === k ? 'on' : ''} onClick={() => setFilter(k)}>{l}</button>)}
        </div>
        <input className="search-s" placeholder="Search students" value={q} onChange={(e) => setQ(e.target.value)} />
        {pending.length > 0 && <button className="btn sm" onClick={approveAll}>Approve all requests</button>}
        {all.length > 0 && <button className="btn ghost sm" onClick={exportCsv}><Icon name="download" size={16} /> CSV</button>}
      </div>
      <datalist id="batches">{batches.map((b) => <option key={b} value={b} />)}</datalist>
      {list.length === 0 ? <Empty icon="users" title={filter === 'pending' ? 'No pending requests' : 'No students yet'}>Share your institute link from Overview so students can send join requests.</Empty> : (
        <div className="table-wrap">
          <table className="table">
            <thead><tr><th>Student</th><th>Contact</th><th>Batch</th><th>Status</th><th /></tr></thead>
            <tbody>
              {list.map((m) => (
                <tr key={m.id}>
                  <td><b>{m.student_name || 'Student'}</b><div className="muted sm">{m.class_level}{m.message ? ` · “${m.message}”` : ''}</div></td>
                  <td className="sm">{m.student_phone && <a href={`tel:${m.student_phone}`}>{m.student_phone}</a>}<div className="muted">{m.student_email}</div></td>
                  <td><input className="cell-input" list="batches" defaultValue={m.batch || ''} placeholder="Assign batch" onBlur={(e) => e.target.value !== (m.batch || '') && upd(m, { batch: e.target.value || null })} /></td>
                  <td><Pill tone={m.status === 'approved' ? 'green' : m.status === 'pending' ? 'amber' : 'red'}>{m.status}</Pill></td>
                  <td className="nowrap">
                    {m.status !== 'approved' && <button className="btn sm" onClick={() => upd(m, { status: 'approved' })}>Approve</button>}
                    {m.status === 'pending' && <button className="btn ghost sm" onClick={() => upd(m, { status: 'rejected' })}>Reject</button>}
                    {m.status === 'approved' && <Confirm text="Remove?" onYes={() => remove(m)}><Icon name="trash" size={16} /></Confirm>}
                  </td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      )}
    </div>
  )
}

/* ---------------- Planner ---------------- */
function Planner({ inst }) {
  const { data, loading, reload } = useQuery(() => supabase.from('inst_planner').select('*').eq('institute_id', inst.id).order('starts_at'), [inst.id])
  const [edit, setEdit] = useState(null)
  async function setStatus(x, status) { const { error } = await supabase.from('inst_planner').update({ status }).eq('id', x.id); if (error) toast(errMsg(error), 'err'); else reload() }
  async function del(x) { const { error } = await supabase.from('inst_planner').delete().eq('id', x.id); if (error) toast(errMsg(error), 'err'); else reload() }
  return (
    <div>
      <div className="toolbar"><h2 className="grow">Lecture planner</h2><button className="btn" onClick={() => setEdit({})}><Icon name="plus" size={18} /> Plan a lecture</button></div>
      {loading ? <Spinner /> : <PlannerList items={data || []} renderActions={(x) => (
        <>
          {x.status === 'planned' && <button className="btn ghost sm" onClick={() => setStatus(x, 'done')} title="Mark done"><Icon name="check" size={16} /></button>}
          {x.status === 'planned' && <button className="btn ghost sm" onClick={() => setStatus(x, 'cancelled')}>Cancel</button>}
          {x.status !== 'planned' && <button className="btn ghost sm" onClick={() => setStatus(x, 'planned')}>Reopen</button>}
          <button className="btn ghost sm" onClick={() => setEdit(x)} aria-label="Edit"><Icon name="edit" size={16} /></button>
          <Confirm text="Delete?" onYes={() => del(x)}><Icon name="trash" size={16} /></Confirm>
        </>
      )} />}
      <PlannerModal inst={inst} item={edit} onClose={() => setEdit(null)} onSaved={() => { setEdit(null); reload() }} />
    </div>
  )
}

function PlannerModal({ inst, item, onClose, onSaved }) {
  const [f, setF] = useState({})
  const [repeat, setRepeat] = useState(1)
  const [busy, setBusy] = useState(false)
  useEffect(() => {
    if (!item) return
    const d = new Date(); d.setDate(d.getDate() + 1); d.setHours(16, 0, 0, 0)
    setF({ title: item.title || '', subject: item.subject || '', chapter: item.chapter || '', batch: item.batch || '', teacher: item.teacher || '',
      starts_at: toLocalInput(item.starts_at || d), duration_min: item.duration_min || 60, location: item.location || '', meeting_url: item.meeting_url || '', notes: item.notes || '' })
    setRepeat(1)
  }, [item])
  const set = (k) => (e) => setF({ ...f, [k]: e.target.value })
  async function save(e) {
    e.preventDefault(); setBusy(true)
    const base = { ...f, duration_min: Number(f.duration_min) || 60, institute_id: inst.id }
    for (const k of ['subject', 'chapter', 'batch', 'teacher', 'location', 'meeting_url', 'notes']) if (!base[k]) base[k] = null
    let res
    if (item?.id) res = await supabase.from('inst_planner').update({ ...base, starts_at: fromLocalInput(f.starts_at) }).eq('id', item.id)
    else {
      const rows = Array.from({ length: Math.max(1, Number(repeat) || 1) }, (_, i) => { const d = new Date(f.starts_at); d.setDate(d.getDate() + 7 * i); return { ...base, starts_at: d.toISOString() } })
      res = await supabase.from('inst_planner').insert(rows)
    }
    setBusy(false)
    if (res.error) return toast(errMsg(res.error), 'err')
    toast(item?.id ? 'Lecture updated' : repeat > 1 ? `${repeat} weekly lectures planned` : 'Lecture planned'); onSaved()
  }
  return (
    <Modal open={!!item} onClose={onClose} title={item?.id ? 'Edit lecture' : 'Plan a lecture'}>
      <form className="form-grid" onSubmit={save}>
        <Field label="Topic / title" full><input required value={f.title || ''} onChange={set('title')} placeholder="e.g. Rotational Motion – Part 2" /></Field>
        <Field label="Subject"><input value={f.subject || ''} onChange={set('subject')} /></Field>
        <Field label="Chapter"><input value={f.chapter || ''} onChange={set('chapter')} /></Field>
        <Field label="Date & time"><input type="datetime-local" required value={f.starts_at || ''} onChange={set('starts_at')} /></Field>
        <Field label="Duration (min)"><input type="number" min={10} value={f.duration_min || 60} onChange={set('duration_min')} /></Field>
        <Field label="Batch" hint="Leave blank for all students"><input value={f.batch || ''} onChange={set('batch')} /></Field>
        <Field label="Teacher"><input value={f.teacher || ''} onChange={set('teacher')} /></Field>
        <Field label="Room / location"><input value={f.location || ''} onChange={set('location')} /></Field>
        <Field label="Online class link"><input value={f.meeting_url || ''} onChange={set('meeting_url')} placeholder="Google Meet / Zoom" /></Field>
        <Field label="Notes for students" full><textarea rows={2} value={f.notes || ''} onChange={set('notes')} /></Field>
        {!item?.id && <Field label="Repeat weekly" hint="Creates the same lecture for the next N weeks"><select value={repeat} onChange={(e) => setRepeat(e.target.value)}>{[1, 2, 4, 8, 12, 16].map((n) => <option key={n} value={n}>{n === 1 ? "Don't repeat" : `${n} weeks`}</option>)}</select></Field>}
        <button className="btn block full" disabled={busy}>{busy ? 'Saving…' : 'Save'}</button>
      </form>
    </Modal>
  )
}

/* ---------------- Lectures ---------------- */
function Lectures({ inst }) {
  const { data, loading, reload } = useQuery(() => supabase.from('inst_lectures').select('*').eq('institute_id', inst.id).order('created_at', { ascending: false }), [inst.id])
  const [open, setOpen] = useState(false)
  async function del(v) {
    if (v.file_path) await supabase.storage.from('institute-files').remove([v.file_path])
    const { error } = await supabase.from('inst_lectures').delete().eq('id', v.id)
    if (error) toast(errMsg(error), 'err'); else { toast('Lecture deleted'); reload() }
  }
  return (
    <div>
      <div className="toolbar"><h2 className="grow">Lectures</h2><button className="btn" onClick={() => setOpen(true)}><Icon name="plus" size={18} /> Add lecture</button></div>
      {loading ? <Spinner /> : <VideoList items={data || []} renderActions={(v) => <Confirm text="Delete?" onYes={() => del(v)}><Icon name="trash" size={16} /> Delete</Confirm>} />}
      <UploadModal kind="lecture" inst={inst} open={open} onClose={() => setOpen(false)} onSaved={() => { setOpen(false); reload() }} />
    </div>
  )
}

/* ---------------- Notes ---------------- */
function Notes({ inst }) {
  const { data, loading, reload } = useQuery(() => supabase.from('inst_notes').select('*').eq('institute_id', inst.id).order('created_at', { ascending: false }), [inst.id])
  const [open, setOpen] = useState(false)
  async function del(n) {
    if (n.file_path) await supabase.storage.from('institute-files').remove([n.file_path])
    const { error } = await supabase.from('inst_notes').delete().eq('id', n.id)
    if (error) toast(errMsg(error), 'err'); else { toast('Notes deleted'); reload() }
  }
  return (
    <div>
      <div className="toolbar"><h2 className="grow">Class notes</h2><button className="btn" onClick={() => setOpen(true)}><Icon name="plus" size={18} /> Upload notes</button></div>
      {loading ? <Spinner /> : <NotesList items={data || []} bucket="institute-files" renderActions={(n) => <Confirm text="Delete?" onYes={() => del(n)}><Icon name="trash" size={16} /></Confirm>} />}
      <UploadModal kind="notes" inst={inst} open={open} onClose={() => setOpen(false)} onSaved={() => { setOpen(false); reload() }} />
    </div>
  )
}

function UploadModal({ kind, inst, open, onClose, onSaved }) {
  const lecture = kind === 'lecture'
  const [f, setF] = useState({})
  const [src, setSrc] = useState('file')
  const [file, setFile] = useState(null)
  const [busy, setBusy] = useState(false)
  useEffect(() => { if (open) { setF({ title: '', subject: '', chapter: '', batch: '', description: '', url: '' }); setFile(null); setSrc(lecture ? 'link' : 'file') } }, [open, lecture])
  const set = (k) => (e) => setF({ ...f, [k]: e.target.value })
  async function save(e) {
    e.preventDefault(); setBusy(true)
    try {
      let path = null
      if (src === 'file') {
        if (!file) throw new Error('Choose a file to upload')
        path = await uploadFile('institute-files', `${inst.id}/${lecture ? 'lectures' : 'notes'}`, file)
      } else if (!f.url) throw new Error('Paste a link')
      const common = { institute_id: inst.id, title: f.title, subject: f.subject || null, chapter: f.chapter || null, batch: f.batch || null }
      const row = lecture
        ? { ...common, description: f.description || null, video_url: src === 'link' ? f.url : null, file_path: path, file_name: file?.name || null }
        : { ...common, file_path: path, file_name: file?.name || null, size_bytes: file?.size || null, link_url: src === 'link' ? f.url : null }
      const { error } = await supabase.from(lecture ? 'inst_lectures' : 'inst_notes').insert(row)
      if (error) throw error
      toast(lecture ? 'Lecture added' : 'Notes uploaded'); onSaved()
    } catch (err) { toast(errMsg(err), 'err') }
    setBusy(false)
  }
  return (
    <Modal open={open} onClose={onClose} title={lecture ? 'Add a lecture' : 'Upload class notes'}>
      <form className="form-grid" onSubmit={save}>
        <Field label="Title" full><input required value={f.title || ''} onChange={set('title')} placeholder={lecture ? 'e.g. Electrostatics L-3' : 'e.g. Organic Chemistry – GOC notes'} /></Field>
        <Field label="Subject"><input value={f.subject || ''} onChange={set('subject')} /></Field>
        <Field label="Chapter"><input value={f.chapter || ''} onChange={set('chapter')} /></Field>
        <Field label="Batch" hint="Leave blank for all students" full><input value={f.batch || ''} onChange={set('batch')} /></Field>
        <div className="full">
          <div className="seg small">
            <button type="button" className={src === 'link' ? 'on' : ''} onClick={() => setSrc('link')}>{lecture ? 'YouTube / video link' : 'Drive / web link'}</button>
            <button type="button" className={src === 'file' ? 'on' : ''} onClick={() => setSrc('file')}>Upload file</button>
          </div>
        </div>
        {src === 'link' ? <Field label={lecture ? 'Video link' : 'Link'} hint={lecture ? 'Unlisted YouTube links work best for long lectures' : null} full><input required value={f.url || ''} onChange={set('url')} placeholder="https://" /></Field>
          : <Field label={lecture ? 'Video file' : 'File (PDF, image, doc)'} hint={file ? `${file.name} · ${bytes(file.size)}` : 'Max 50 MB'} full>
            <input type="file" accept={lecture ? 'video/*' : '.pdf,image/*,.doc,.docx,.ppt,.pptx'} onChange={(e) => setFile(e.target.files?.[0] || null)} />
          </Field>}
        {lecture && <Field label="Description" full><textarea rows={2} value={f.description || ''} onChange={set('description')} /></Field>}
        <button className="btn block full" disabled={busy}>{busy ? 'Uploading…' : 'Save'}</button>
      </form>
    </Modal>
  )
}

/* ---------------- Enquiries ---------------- */
function Enquiries({ inst }) {
  const { data, loading, reload } = useQuery(() => supabase.from('queries').select('*').eq('institute_id', inst.id).order('created_at', { ascending: false }), [inst.id])
  async function upd(q, patch) { const { error } = await supabase.from('queries').update(patch).eq('id', q.id); if (error) toast(errMsg(error), 'err'); else reload() }
  if (loading) return <Spinner />
  if (!(data || []).length) return <Empty icon="inbox" title="No enquiries yet">Students who enquire from your Nextute page show up here.</Empty>
  return (
    <div className="stack">
      {data.map((q) => (
        <div key={q.id} className="card pad enq">
          <div className="enq-main">
            <div className="row-ic gap wrap"><b>{q.student_name}</b><span className="muted sm">{fmtDateTime(q.created_at)}</span></div>
            <div className="sm"><a href={`tel:${q.student_phone}`}>{q.student_phone}</a>{q.student_email && <> · {q.student_email}</>}</div>
            <div className="muted sm">{[q.class_level, q.exam_interest, q.preferred_batch].filter(Boolean).join(' · ')}</div>
            {q.message && <p className="sm">“{q.message}”</p>}
            <input className="cell-input" defaultValue={q.institute_note || ''} placeholder="Private note (e.g. called, visiting Sunday)" onBlur={(e) => e.target.value !== (q.institute_note || '') && upd(q, { institute_note: e.target.value })} />
          </div>
          <div className="enq-side">
            <select value={q.status} onChange={(e) => upd(q, { status: e.target.value })} aria-label="Status">
              {['new', 'contacted', 'visited', 'admitted', 'closed'].map((s) => <option key={s} value={s}>{s[0].toUpperCase() + s.slice(1)}</option>)}
            </select>
            <a className="btn sm outline" href={`https://wa.me/91${(q.student_phone || '').replace(/\D/g, '').slice(-10)}`} target="_blank" rel="noreferrer">WhatsApp</a>
          </div>
        </div>
      ))}
    </div>
  )
}

