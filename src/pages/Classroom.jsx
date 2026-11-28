import { useMemo, useState } from 'react'
import { Link, bytes, errMsg, fmtDate, fmtDateTime, fmtTime, signedUrl, supabase, toast, useAuth, useQuery, youtubeId } from '../lib.jsx'
import { Empty, Icon, Modal, PageHead, Pill, Spinner, Tabs } from '../components/ui.jsx'

const forBatch = (batch) => (x) => !batch || !x.batch || x.batch.toLowerCase() === batch.toLowerCase()

export default function Classroom({ instituteId }) {
  const { user } = useAuth()
  const inst = useQuery(() => supabase.from('institutes').select('id,name,slug,area,city').eq('id', instituteId).maybeSingle(), [instituteId])
  const mem = useQuery(() => supabase.from('institute_members').select('*').eq('institute_id', instituteId).eq('student_id', user.id).maybeSingle(), [instituteId])
  const [tab, setTab] = useState('planner')

  if (inst.loading || mem.loading) return <Spinner />
  if (!inst.data) return <div className="container narrow"><Empty title="Institute not found" /></div>
  if (mem.data?.status !== 'approved') {
    return (
      <div className="container narrow">
        <Empty icon="users" title={mem.data?.status === 'pending' ? 'Waiting for approval' : 'Join this institute first'}
          action={<Link className="btn" to={`/institute/${inst.data.slug}`}>Go to institute page</Link>}>
          {mem.data?.status === 'pending' ? `${inst.data.name} will approve your request soon.` : 'Send a join request from the institute page to access its classroom.'}
        </Empty>
      </div>
    )
  }
  const batch = mem.data.batch
  return (
    <div className="container">
      <PageHead back="/learn" title={inst.data.name} sub={['Classroom', batch && `Batch: ${batch}`].filter(Boolean).join(' · ')} />
      <Tabs value={tab} onChange={setTab} tabs={[
        { id: 'planner', label: 'Planner', icon: 'cal' }, { id: 'lectures', label: 'Lectures', icon: 'play' },
        { id: 'notes', label: 'Notes', icon: 'file' }, { id: 'tests', label: 'Tests', icon: 'test' }]} />
      {tab === 'planner' && <StudentPlanner instituteId={instituteId} batch={batch} />}
      {tab === 'lectures' && <StudentLectures instituteId={instituteId} batch={batch} />}
      {tab === 'notes' && <StudentNotes instituteId={instituteId} batch={batch} />}
      {tab === 'tests' && <StudentTests instituteId={instituteId} batch={batch} />}
    </div>
  )
}

function StudentPlanner({ instituteId, batch }) {
  const { data, loading } = useQuery(() => supabase.from('inst_planner').select('*').eq('institute_id', instituteId).order('starts_at'), [instituteId])
  if (loading) return <Spinner />
  return <PlannerList items={(data || []).filter(forBatch(batch))} />
}
function StudentLectures({ instituteId, batch }) {
  const { data, loading } = useQuery(() => supabase.from('inst_lectures').select('*').eq('institute_id', instituteId).order('created_at', { ascending: false }), [instituteId])
  if (loading) return <Spinner />
  return <VideoList items={(data || []).filter(forBatch(batch))} bucket="institute-files" />
}
function StudentNotes({ instituteId, batch }) {
  const { data, loading } = useQuery(() => supabase.from('inst_notes').select('*').eq('institute_id', instituteId).order('created_at', { ascending: false }), [instituteId])
  if (loading) return <Spinner />
  return <NotesList items={(data || []).filter(forBatch(batch))} bucket="institute-files" />
}
function StudentTests({ instituteId, batch }) {
  const tests = useQuery(() => supabase.from('inst_tests').select('*').eq('institute_id', instituteId).eq('is_published', true).order('starts_at', { ascending: false, nullsFirst: false }), [instituteId])
  const attempts = useQuery(() => supabase.from('inst_test_attempts').select('test_id,submitted_at,score'), [instituteId])
  if (tests.loading) return <Spinner />
  return <TestsList kind="inst" tests={(tests.data || []).filter(forBatch(batch))} attempts={attempts.data || []} />
}

/* ---------- shared lists (used by course pages too) ---------- */
function SubjectFilter({ items, value, onChange }) {
  const subs = [...new Set(items.map((x) => x.subject || x.chapter).filter(Boolean))]
  if (subs.length < 2) return null
  return (
    <div className="chips mb">
      <button className={'chip-btn' + (!value ? ' on' : '')} onClick={() => onChange('')}>All</button>
      {subs.map((s) => <button key={s} className={'chip-btn' + (value === s ? ' on' : '')} onClick={() => onChange(s)}>{s}</button>)}
    </div>
  )
}

export function PlannerList({ items, renderActions }) {
  const [showPast, setShowPast] = useState(false)
  const now = Date.now()
  const upcoming = items.filter((x) => new Date(x.starts_at).getTime() + (x.duration_min || 60) * 60000 >= now)
  const past = items.filter((x) => !upcoming.includes(x)).reverse()
  const groups = useMemo(() => {
    const g = {}
    for (const x of showPast ? past : upcoming) { const k = new Date(x.starts_at).toDateString(); (g[k] = g[k] || []).push(x) }
    return Object.entries(g)
  }, [items, showPast]) // eslint-disable-line
  return (
    <div>
      <div className="seg small mb">
        <button className={!showPast ? 'on' : ''} onClick={() => setShowPast(false)}>Upcoming ({upcoming.length})</button>
        <button className={showPast ? 'on' : ''} onClick={() => setShowPast(true)}>Past ({past.length})</button>
      </div>
      {groups.length === 0 ? <Empty icon="cal" title={showPast ? 'No past lectures' : 'No upcoming lectures planned'} /> : groups.map(([day, list]) => {
        const d = new Date(day); const today = new Date().toDateString() === day
        return (
          <div key={day} className="day">
            <div className="day-head"><b>{today ? 'Today' : d.toLocaleDateString('en-IN', { weekday: 'long' })}</b><span className="muted">{fmtDate(d)}</span></div>
            {list.map((x) => (
              <div key={x.id} className={'slot' + (x.status === 'cancelled' ? ' cancelled' : '')}>
                <div className="slot-time"><b>{fmtTime(x.starts_at)}</b><span className="muted sm">{x.duration_min} min</span></div>
                <div className="slot-body">
                  <div className="row-ic gap wrap"><b>{x.title}</b>{x.status !== 'planned' && <Pill tone={x.status === 'done' ? 'green' : 'red'}>{x.status}</Pill>}{x.batch && <Pill>{x.batch}</Pill>}</div>
                  <div className="muted sm">{[x.subject, x.chapter, x.teacher && `by ${x.teacher}`, x.location].filter(Boolean).join(' · ')}</div>
                  {x.notes && <div className="sm">{x.notes}</div>}
                  {x.meeting_url && x.status === 'planned' && <a className="btn sm mt-s" href={x.meeting_url} target="_blank" rel="noreferrer">Join online class</a>}
                </div>
                {renderActions && <div className="slot-actions">{renderActions(x)}</div>}
              </div>
            ))}
          </div>
        )
      })}
    </div>
  )
}

export function VideoList({ items, bucket = 'institute-files', renderActions }) {
  const [sub, setSub] = useState('')
  const [playing, setPlaying] = useState(null)
  const list = items.filter((x) => !sub || x.subject === sub || x.chapter === sub)
  async function play(v) {
    try {
      if (v.file_path) setPlaying({ ...v, src: await signedUrl(bucket, v.file_path, 4 * 3600) })
      else setPlaying(v)
    } catch (e) { toast(errMsg(e), 'err') }
  }
  if (!items.length) return <Empty icon="play" title="No lectures yet">Lectures uploaded by your teachers will appear here.</Empty>
  return (
    <>
      <SubjectFilter items={items} value={sub} onChange={setSub} />
      <div className="vlist">
        {list.map((v) => {
          const yid = youtubeId(v.video_url)
          return (
            <div key={v.id} className="vitem">
              <button className="vthumb" onClick={() => play(v)} aria-label={`Play ${v.title}`}>
                {yid ? <img src={`https://i.ytimg.com/vi/${yid}/mqdefault.jpg`} alt="" loading="lazy" /> : <div className="vthumb-ph" />}
                <span className="vplay"><Icon name="play" size={22} fill="currentColor" /></span>
                {v.live && <span className="live">LIVE</span>}
              </button>
              <div className="vinfo">
                <b className="clamp2">{v.title}</b>
                <span className="muted sm">{[v.subject, v.chapter].filter(Boolean).join(' · ')}</span>
                <span className="muted sm">{v.starts_at ? fmtDateTime(v.starts_at) : fmtDate(v.created_at)}{v.batch ? ` · ${v.batch}` : ''}</span>
                {renderActions && <div className="row-ic gap mt-s">{renderActions(v)}</div>}
              </div>
            </div>
          )
        })}
      </div>
      <Modal open={!!playing} onClose={() => setPlaying(null)} title={playing?.title} wide>
        {playing && (playing.src ? <video className="player" src={playing.src} controls autoPlay controlsList="nodownload" />
          : youtubeId(playing.video_url) ? <div className="video"><iframe src={`https://www.youtube.com/embed/${youtubeId(playing.video_url)}?autoplay=1&rel=0&modestbranding=1`} title={playing.title} allow="autoplay; encrypted-media; fullscreen" allowFullScreen /></div>
            : playing.video_url ? <a className="btn" href={playing.video_url} target="_blank" rel="noreferrer">Open lecture link <Icon name="ext" size={16} /></a> : <p>No video attached.</p>)}
        {playing?.description && <p className="mt">{playing.description}</p>}
      </Modal>
    </>
  )
}

export function NotesList({ items, bucket, renderActions }) {
  const [sub, setSub] = useState('')
  async function open(n) {
    if (n.link_url && !n.file_path) return window.open(n.link_url, '_blank', 'noopener')
    try { window.open(await signedUrl(bucket, n.file_path, 3600), '_blank', 'noopener') } catch (e) { toast(errMsg(e), 'err') }
  }
  if (!items.length) return <Empty icon="file" title="No notes yet">Class notes shared by your teachers will appear here.</Empty>
  const list = items.filter((x) => !sub || x.subject === sub || x.chapter === sub)
  return (
    <>
      <SubjectFilter items={items} value={sub} onChange={setSub} />
      <div className="nlist">
        {list.map((n) => (
          <div key={n.id} className="nitem">
            <div className="nicon"><Icon name="file" /></div>
            <div className="ninfo">
              <b>{n.title}</b>
              <span className="muted sm">{[n.subject, n.chapter, n.batch, bytes(n.size_bytes), fmtDate(n.created_at)].filter(Boolean).join(' · ')}</span>
            </div>
            <div className="row-ic gap">
              <button className="btn sm outline" onClick={() => open(n)}><Icon name="download" size={16} /> Open</button>
              {renderActions && renderActions(n)}
            </div>
          </div>
        ))}
      </div>
    </>
  )
}

export function testState(t, att) {
  const now = Date.now()
  if (att?.submitted_at) return { label: 'Completed', tone: 'green', can: 'result' }
  if (t.starts_at && new Date(t.starts_at).getTime() > now) return { label: `Starts ${fmtDateTime(t.starts_at)}`, tone: 'amber', can: null }
  if (t.ends_at && new Date(t.ends_at).getTime() < now && !att) return { label: 'Closed', tone: 'red', can: null }
  if (att) return { label: 'In progress', tone: 'amber', can: 'resume' }
  return { label: 'Live now', tone: 'teal', can: 'start' }
}

export function TestsList({ kind, tests, attempts }) {
  if (!tests.length) return <Empty icon="test" title="No tests yet">Tests published by your teachers will appear here.</Empty>
  const byTest = Object.fromEntries(attempts.map((a) => [a.test_id, a]))
  return (
    <div className="tlist">
      {tests.map((t) => {
        const a = byTest[t.id]; const st = testState(t, a)
        return (
          <div key={t.id} className="titem">
            <div className="ticon"><Icon name="test" /></div>
            <div className="tinfo">
              <b>{t.title}</b>
              <span className="muted sm">{[t.subject, `${t.duration_min} min`, `+${t.marks_correct}/−${t.marks_wrong}`, t.ends_at && `till ${fmtDateTime(t.ends_at)}`].filter(Boolean).join(' · ')}</span>
              <div><Pill tone={st.tone}>{st.label}</Pill>{a?.submitted_at && <b className="sm" style={{ marginLeft: 8 }}>Score: {Number(a.score)}</b>}</div>
            </div>
            {st.can && <Link className={'btn sm' + (st.can === 'result' ? ' outline' : '')} to={`/test/${kind}/${t.id}`}>{st.can === 'start' ? 'Start test' : st.can === 'resume' ? 'Resume' : 'View result'}</Link>}
          </div>
        )
      })}
    </div>
  )
}
