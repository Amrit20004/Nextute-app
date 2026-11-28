// Course content manager for mentors (assigned courses) and admin
import { useEffect, useState } from 'react'
import { bytes, errMsg, fmtDate, fromLocalInput, supabase, toLocalInput, toast, uploadFile, useQuery, youtubeId } from '../lib.jsx'
import { Confirm, Empty, Field, Icon, Modal, Spinner, Tabs } from '../components/ui.jsx'
import { NotesList, VideoList } from './Classroom.jsx'
import DashTests, { courseTestsCfg } from './DashTests.jsx'

export default function CourseContent({ slug, title, onBack }) {
  const [tab, setTab] = useState('videos')
  return (
    <div>
      <div className="toolbar">
        {onBack && <button className="icon-btn" onClick={onBack} aria-label="Back"><Icon name="back" /></button>}
        <h2 className="grow">{title || slug}</h2>
      </div>
      <Tabs value={tab} onChange={setTab} tabs={[
        { id: 'videos', label: 'Lectures', icon: 'play' }, { id: 'notes', label: 'Notes', icon: 'file' },
        { id: 'tests', label: 'Tests', icon: 'test' }, { id: 'students', label: 'Students', icon: 'users' }]} />
      {tab === 'videos' && <Videos slug={slug} />}
      {tab === 'notes' && <Notes slug={slug} />}
      {tab === 'tests' && <DashTests cfg={courseTestsCfg(slug)} />}
      {tab === 'students' && <Students slug={slug} />}
    </div>
  )
}

function Videos({ slug }) {
  const { data, loading, reload } = useQuery(() => supabase.from('course_videos').select('*').eq('course_slug', slug).order('starts_at', { ascending: false, nullsFirst: false }).order('created_at', { ascending: false }), [slug])
  const [edit, setEdit] = useState(null)
  async function del(v) { const { error } = await supabase.from('course_videos').delete().eq('id', v.id); if (error) toast(errMsg(error), 'err'); else reload() }
  const items = (data || []).map((v) => ({ ...v, video_url: v.youtube_id, live: v.kind === 'live' }))
  return (
    <div>
      <div className="toolbar"><span className="grow muted sm">Add live classes (YouTube Live link) or recorded lectures (unlisted YouTube links).</span><button className="btn" onClick={() => setEdit({})}><Icon name="plus" size={18} /> Add lecture</button></div>
      {loading ? <Spinner /> : <VideoList items={items} renderActions={(v) => (<><button className="btn ghost sm" onClick={() => setEdit(data.find((x) => x.id === v.id))}><Icon name="edit" size={16} /></button><Confirm text="Delete?" onYes={() => del(v)}><Icon name="trash" size={16} /></Confirm></>)} />}
      <VideoModal slug={slug} item={edit} onClose={() => setEdit(null)} onSaved={() => { setEdit(null); reload() }} />
    </div>
  )
}

function VideoModal({ slug, item, onClose, onSaved }) {
  const [f, setF] = useState({})
  useEffect(() => { if (item) setF({ title: item.title || '', chapter: item.chapter || '', description: item.description || '', url: item.youtube_id ? `https://youtu.be/${item.youtube_id}` : '', kind: item.kind || 'recorded', starts_at: toLocalInput(item.starts_at), duration_min: item.duration_min || 60 }) }, [item])
  const set = (k) => (e) => setF({ ...f, [k]: e.target.value })
  async function save(e) {
    e.preventDefault()
    const yid = youtubeId(f.url)
    if (!yid) return toast('Paste a valid YouTube link', 'err')
    const row = { course_slug: slug, title: f.title, chapter: f.chapter || null, description: f.description || null, youtube_id: yid, kind: f.kind, starts_at: fromLocalInput(f.starts_at), duration_min: Number(f.duration_min) || 60 }
    const res = item?.id ? await supabase.from('course_videos').update(row).eq('id', item.id) : await supabase.from('course_videos').insert(row)
    if (res.error) return toast(errMsg(res.error), 'err')
    toast('Lecture saved'); onSaved()
  }
  return (
    <Modal open={!!item} onClose={onClose} title={item?.id ? 'Edit lecture' : 'Add lecture'}>
      <form className="form-grid" onSubmit={save}>
        <Field label="Title" full><input required value={f.title || ''} onChange={set('title')} /></Field>
        <Field label="Type"><select value={f.kind} onChange={set('kind')}><option value="recorded">Recorded</option><option value="live">Live class</option></select></Field>
        <Field label="Chapter"><input value={f.chapter || ''} onChange={set('chapter')} /></Field>
        <Field label="YouTube link" full><input required value={f.url || ''} onChange={set('url')} placeholder="https://youtu.be/…" /></Field>
        <Field label={f.kind === 'live' ? 'Live at' : 'Published at'} hint="Optional"><input type="datetime-local" value={f.starts_at || ''} onChange={set('starts_at')} /></Field>
        <Field label="Duration (min)"><input type="number" value={f.duration_min || 60} onChange={set('duration_min')} /></Field>
        <Field label="Description" full><textarea rows={2} value={f.description || ''} onChange={set('description')} /></Field>
        <button className="btn block full">Save</button>
      </form>
    </Modal>
  )
}

function Notes({ slug }) {
  const { data, loading, reload } = useQuery(() => supabase.from('course_notes').select('*').eq('course_slug', slug).order('created_at', { ascending: false }), [slug])
  const [open, setOpen] = useState(false)
  const [f, setF] = useState({ title: '', chapter: '' })
  const [file, setFile] = useState(null)
  const [busy, setBusy] = useState(false)
  async function save(e) {
    e.preventDefault(); if (!file) return toast('Choose a file', 'err'); setBusy(true)
    try {
      const path = await uploadFile('course-files', slug, file)
      const { error } = await supabase.from('course_notes').insert({ course_slug: slug, title: f.title, chapter: f.chapter || null, file_path: path, file_name: file.name, size_bytes: file.size })
      if (error) throw error
      toast('Notes uploaded'); setOpen(false); setF({ title: '', chapter: '' }); setFile(null); reload()
    } catch (err) { toast(errMsg(err), 'err') }
    setBusy(false)
  }
  async function del(n) {
    await supabase.storage.from('course-files').remove([n.file_path])
    const { error } = await supabase.from('course_notes').delete().eq('id', n.id)
    if (error) toast(errMsg(error), 'err'); else reload()
  }
  return (
    <div>
      <div className="toolbar"><span className="grow" /><button className="btn" onClick={() => setOpen(true)}><Icon name="plus" size={18} /> Upload notes</button></div>
      {loading ? <Spinner /> : <NotesList items={data || []} bucket="course-files" renderActions={(n) => <Confirm text="Delete?" onYes={() => del(n)}><Icon name="trash" size={16} /></Confirm>} />}
      <Modal open={open} onClose={() => setOpen(false)} title="Upload notes">
        <form className="stack" onSubmit={save}>
          <Field label="Title"><input required value={f.title} onChange={(e) => setF({ ...f, title: e.target.value })} /></Field>
          <Field label="Chapter"><input value={f.chapter} onChange={(e) => setF({ ...f, chapter: e.target.value })} /></Field>
          <Field label="File (PDF, image, doc)" hint={file ? `${file.name} · ${bytes(file.size)}` : 'Max 50 MB'}><input type="file" accept=".pdf,image/*,.doc,.docx,.ppt,.pptx" onChange={(e) => setFile(e.target.files?.[0] || null)} /></Field>
          <button className="btn" disabled={busy}>{busy ? 'Uploading…' : 'Upload'}</button>
        </form>
      </Modal>
    </div>
  )
}

function Students({ slug }) {
  const { data, loading } = useQuery(() => supabase.from('course_enrollments').select('*').eq('course_slug', slug).eq('status', 'paid').order('paid_at', { ascending: false }), [slug])
  if (loading) return <Spinner />
  if (!(data || []).length) return <Empty icon="users" title="No enrolled students yet" />
  return (
    <div className="table-wrap">
      <table className="table">
        <thead><tr><th>Student</th><th>Phone</th><th>Email</th><th>Enrolled</th></tr></thead>
        <tbody>{data.map((e) => <tr key={e.id}><td><b>{e.name || 'Student'}</b></td><td className="sm"><a href={`tel:${e.phone}`}>{e.phone}</a></td><td className="sm">{e.email}</td><td className="sm">{fmtDate(e.paid_at || e.created_at)}</td></tr>)}</tbody>
      </table>
    </div>
  )
}
