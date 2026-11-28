import { useEffect, useState } from 'react'
import { Link, errMsg, fmtDate, fmtDateTime, inr, supabase, toast, useAuth, useQuery } from '../lib.jsx'
import { Empty, Field, Icon, Modal, PageHead, Pill, Spinner, Tabs } from '../components/ui.jsx'
import { CourseCard } from '../components/cards.jsx'
import { NotesList, TestsList, VideoList } from './Classroom.jsx'
import { checkout } from '../pay.js'
import { isNative } from '../native.js'

export function CourseList() {
  const { user } = useAuth()
  const { data, loading } = useQuery(() => supabase.from('courses').select('*').eq('is_active', true).order('created_at', { ascending: false }))
  const mine = useQuery(() => supabase.from('course_enrollments').select('course_slug').eq('user_id', user.id).eq('status', 'paid'), [user.id])
  const enrolled = new Set((mine.data || []).map((e) => e.course_slug))
  const [tab, setTab] = useState('all')
  const list = (data || []).filter((c) => tab === 'all' || enrolled.has(c.slug))
  return (
    <div className="container">
      <PageHead title="Courses" sub="Live & recorded batches by Nextute mentors" />
      <Tabs value={tab} onChange={setTab} tabs={[{ id: 'all', label: 'All courses', icon: 'play' }, { id: 'mine', label: `My courses (${enrolled.size})`, icon: 'book' }]} />
      {loading ? <Spinner /> : !list.length ? (
        <Empty icon="play" title={tab === 'mine' ? "You haven't enrolled in a course yet" : 'New courses coming soon'} action={tab === 'mine' ? <button className="btn" onClick={() => setTab('all')}>Browse courses</button> : null} />
      ) : (
        <div className="grid-cards">{list.map((c) => <CourseCard key={c.slug} c={c} enrolled={enrolled.has(c.slug)} />)}</div>
      )}
    </div>
  )
}

export function CoursePage({ slug }) {
  const { user } = useAuth()
  const course = useQuery(() => supabase.from('courses').select('*').eq('slug', slug).maybeSingle(), [slug])
  const enr = useQuery(() => supabase.from('course_enrollments').select('*').eq('course_slug', slug).eq('user_id', user.id).eq('status', 'paid').maybeSingle(), [slug, user.id])
  const [tab, setTab] = useState('videos')
  const [buy, setBuy] = useState(false)

  if (course.loading || enr.loading) return <Spinner />
  const c = course.data
  if (!c) return <div className="container narrow"><Empty title="Course not found" action={<Link to="/courses" className="btn">All courses</Link>} /></div>
  const enrolled = !!enr.data
  const highlights = (c.highlights || []).length ? c.highlights : ['Live & recorded video lectures', 'Downloadable class notes', 'Timed tests with instant results & rank']

  return (
    <div className="container">
      <PageHead back="/courses" title={c.title} sub={[c.mentor_name && `Mentor: ${c.mentor_name}`, c.batch_start && `Starts ${c.batch_start}`].filter(Boolean).join(' · ')} />
      {!enrolled ? (
        <div className="course-hero">
          <div className="stack-lg">
            {c.cover_image && <img src={c.cover_image} alt="" className="course-cover" />}
            <section className="card pad">
              <div className="chips">{c.exam && <Pill tone="teal">{c.exam}</Pill>}{c.batch_start && <Pill tone="green">Starts {c.batch_start}</Pill>}{c.language && <Pill>{c.language}</Pill>}{c.duration_label && <Pill>{c.duration_label}</Pill>}</div>
              <h2 className="mt">About this course</h2>
              <p className="pre">{c.description || 'Live classes, recorded lectures, class notes and chapter-wise tests with ranking.'}</p>
              <h3 className="mt">What you get</h3>
              <ul className="ticks">{highlights.map((h) => <li key={h}><Icon name="check" size={18} /> {h}</li>)}</ul>
            </section>
            {c.mentor_name && (
              <section className="card pad row-ic gap">
                {c.mentor_photo ? <img src={c.mentor_photo} alt="" className="m-av" style={{ width: 56, height: 56 }} /> : <div className="m-av ph" style={{ width: 56, height: 56 }}>{c.mentor_name[0]}</div>}
                <div><span className="muted sm">Your mentor</span><div><b>{c.mentor_name}</b></div></div>
              </section>
            )}
          </div>
          <aside>
            <div className="price-box card pad sticky">
              <span className="muted sm">Course fee</span>
              <div className="row-ic gap"><b className="big-num">{inr(c.price)}</b>{c.original_price > c.price && <s className="muted">{inr(c.original_price)}</s>}</div>
              {isNative ? (
                <div className="alert">Enrolment for this course is open on the Nextute website. Once enrolled, log in here with the same account to start learning.</div>
              ) : (
                <>
                  <button className="btn block lg" onClick={() => setBuy(true)}>Enroll now</button>
                  <p className="sm muted center">Secure payment by Razorpay · UPI, cards, net banking</p>
                </>
              )}
            </div>
          </aside>
        </div>
      ) : (
        <>
          <div className="alert ok row-ic"><Icon name="check" size={18} /> You're enrolled · since {fmtDate(enr.data.paid_at || enr.data.created_at)}</div>
          <Tabs value={tab} onChange={setTab} tabs={[{ id: 'videos', label: 'Lectures', icon: 'play' }, { id: 'notes', label: 'Notes', icon: 'file' }, { id: 'tests', label: 'Tests', icon: 'test' }, { id: 'perf', label: 'My performance', icon: 'chart' }]} />
          {tab === 'videos' && <CourseVideos slug={slug} />}
          {tab === 'notes' && <CourseNotes slug={slug} />}
          {tab === 'tests' && <CourseTests slug={slug} />}
          {tab === 'perf' && <Performance slug={slug} />}
        </>
      )}
      <EnrollModal course={c} open={buy} onClose={() => setBuy(false)} onDone={() => { setBuy(false); enr.reload() }} />
    </div>
  )
}

function EnrollModal({ course, open, onClose, onDone }) {
  const { profile } = useAuth()
  const [f, setF] = useState({})
  const [busy, setBusy] = useState(false)
  useEffect(() => { if (open) setF({ name: profile?.full_name || '', phone: profile?.phone || '' }) }, [open, profile])
  async function pay(e) {
    e.preventDefault(); setBusy(true)
    try {
      await checkout({ kind: 'course', course: course.slug, ...f })
      toast('Payment successful! Welcome to the course.')
      onDone()
    } catch (err) { if (err.message !== 'Payment cancelled') toast(errMsg(err), 'err') }
    setBusy(false)
  }
  return (
    <Modal open={open} onClose={onClose} title="Enroll in course">
      <form className="stack" onSubmit={pay}>
        <div className="price-line"><span>{course.title}</span><b>{inr(course.price)}</b></div>
        <Field label="Your name"><input required value={f.name || ''} onChange={(e) => setF({ ...f, name: e.target.value })} /></Field>
        <Field label="Mobile number"><input required inputMode="numeric" value={f.phone || ''} onChange={(e) => setF({ ...f, phone: e.target.value })} /></Field>
        <button className="btn block lg" disabled={busy}>{busy ? 'Opening payment…' : `Pay ${inr(course.price)}`}</button>
      </form>
    </Modal>
  )
}

function CourseVideos({ slug }) {
  const { data, loading } = useQuery(() => supabase.from('course_videos').select('*').eq('course_slug', slug).order('starts_at', { ascending: false, nullsFirst: false }).order('created_at', { ascending: false }), [slug])
  if (loading) return <Spinner />
  const items = (data || []).map((v) => ({ ...v, video_url: v.youtube_id, live: v.kind === 'live' }))
  return <VideoList items={items} />
}
function CourseNotes({ slug }) {
  const { data, loading } = useQuery(() => supabase.from('course_notes').select('*').eq('course_slug', slug).order('created_at', { ascending: false }), [slug])
  if (loading) return <Spinner />
  return <NotesList items={data || []} bucket="course-files" />
}
function CourseTests({ slug }) {
  const tests = useQuery(() => supabase.from('course_tests').select('*').eq('course_slug', slug).eq('is_published', true).order('starts_at', { ascending: false, nullsFirst: false }), [slug])
  const attempts = useQuery(() => supabase.from('test_attempts').select('test_id,submitted_at,score'), [slug])
  if (tests.loading) return <Spinner />
  return <TestsList kind="course" tests={tests.data || []} attempts={attempts.data || []} />
}

function Performance({ slug }) {
  const { user } = useAuth()
  const { data, loading } = useQuery(async () => {
    const tests = (await supabase.from('course_tests').select('id,title,marks_correct').eq('course_slug', slug)).data || []
    if (!tests.length) return { data: { rows: [], chapters: [] } }
    const att = (await supabase.from('test_attempts').select('*').eq('user_id', user.id).in('test_id', tests.map((t) => t.id)).not('submitted_at', 'is', null).order('submitted_at')).data || []
    const byId = Object.fromEntries(tests.map((t) => [t.id, t]))
    const ch = {}
    for (const a of att) for (const [k, v] of Object.entries(a.chapter_stats || {})) {
      ch[k] = ch[k] || { total: 0, correct: 0 }; ch[k].total += v.total || 0; ch[k].correct += v.correct || 0
    }
    return { data: { rows: att.map((a) => ({ ...a, test: byId[a.test_id] })), chapters: Object.entries(ch).map(([k, v]) => ({ name: k, ...v, pct: v.total ? Math.round((v.correct / v.total) * 100) : 0 })).sort((a, b) => a.pct - b.pct) } }
  }, [slug, user.id])
  if (loading) return <Spinner />
  if (!data.rows.length) return <Empty icon="chart" title="No test results yet">Take a test to see your scores and chapter-wise strengths here.</Empty>
  const best = Math.max(...data.rows.map((r) => Number(r.score)))
  return (
    <div className="stack-lg">
      <div className="stats">
        <div className="stat"><span>Tests taken</span><b>{data.rows.length}</b></div>
        <div className="stat"><span>Best score</span><b>{best}</b></div>
        <div className="stat"><span>Accuracy</span><b>{Math.round((data.rows.reduce((s, r) => s + (r.correct || 0), 0) / Math.max(1, data.rows.reduce((s, r) => s + (r.correct || 0) + (r.wrong || 0), 0))) * 100)}%</b></div>
      </div>
      {data.chapters.length > 0 && (
        <section className="card pad">
          <h3>Chapter-wise accuracy</h3>
          <div className="bars">
            {data.chapters.map((c) => (
              <div key={c.name} className="bar-row">
                <span className="bar-label">{c.name}</span>
                <div className="bar"><i style={{ width: c.pct + '%', background: c.pct < 50 ? 'var(--red)' : c.pct < 75 ? 'var(--amber)' : 'var(--green)' }} /></div>
                <b className="sm">{c.pct}%</b>
              </div>
            ))}
          </div>
          <p className="muted sm">Red chapters need the most revision.</p>
        </section>
      )}
      <section className="card">
        {data.rows.slice().reverse().map((r) => (
          <div key={r.id} className="row-line">
            <div><b>{r.test?.title}</b><div className="muted sm">{fmtDateTime(r.submitted_at)} · ✓ {r.correct} ✗ {r.wrong} – {r.skipped}</div></div>
            <Link to={`/test/course/${r.test_id}`} className="btn sm outline">Score {Number(r.score)}</Link>
          </div>
        ))}
      </section>
    </div>
  )
}
