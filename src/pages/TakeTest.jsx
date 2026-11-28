import { useCallback, useEffect, useRef, useState } from 'react'
import { Link, errMsg, fmtDateTime, supabase, toast } from '../lib.jsx'
import { Empty, Icon, Logo, Spinner } from '../components/ui.jsx'
import { testState } from './Classroom.jsx'

const CFG = {
  inst: { tests: 'inst_tests', q: 'inst_test_questions', keys: 'inst_test_keys', att: 'inst_test_attempts', start: 'inst_start_test', submit: 'inst_submit_test', summary: 'inst_test_summary', back: (t) => `/classroom/${t.institute_id}` },
  course: { tests: 'course_tests', q: 'test_questions', keys: 'test_keys', att: 'test_attempts', start: 'start_test', submit: 'submit_test', summary: 'test_summary', back: (t) => `/course/${t.course_slug}` },
}
const L = 'ABCDEFGH'

export default function TakeTest({ kind, testId }) {
  const cfg = CFG[kind] || CFG.inst
  const [test, setTest] = useState(null)
  const [att, setAtt] = useState(undefined)
  const [qs, setQs] = useState([])
  const [ans, setAns] = useState({})
  const [mark, setMark] = useState({})
  const [cur, setCur] = useState(0)
  const [busy, setBusy] = useState(false)
  const [left, setLeft] = useState(null)
  const [result, setResult] = useState(null)
  const [err, setErr] = useState(null)
  const submitted = useRef(false)
  const storeKey = `nx-test-${testId}`

  const loadQuestions = useCallback(async () => {
    const { data, error } = await supabase.from(cfg.q).select('*').eq('test_id', testId).order('position').order('created_at')
    if (error) throw error
    setQs(data || [])
  }, [cfg.q, testId])

  const loadResult = useCallback(async (a) => {
    await loadQuestions()
    const ids = (await supabase.from(cfg.q).select('id').eq('test_id', testId)).data?.map((x) => x.id) || []
    const keys = ids.length ? (await supabase.from(cfg.keys).select('*').in('question_id', ids)).data || [] : []
    const sum = await supabase.rpc(cfg.summary, { p_test: testId })
    setResult({ attempt: a, keys: Object.fromEntries(keys.map((k) => [k.question_id, k])), summary: sum.data || null })
  }, [cfg, testId, loadQuestions])

  useEffect(() => {
    (async () => {
      try {
        const { data: t, error } = await supabase.from(cfg.tests).select('*').eq('id', testId).maybeSingle()
        if (error) throw error
        if (!t) throw new Error('Test not found or not available to you')
        setTest(t)
        const { data: { user } } = await supabase.auth.getUser()
        const { data: a } = await supabase.from(cfg.att).select('*').eq('test_id', testId).eq('user_id', user.id).maybeSingle()
        setAtt(a || null)
        if (a?.submitted_at) await loadResult(a)
        else if (a) { await loadQuestions(); try { const s = JSON.parse(localStorage.getItem(storeKey) || '{}'); setAns(s.ans || {}); setMark(s.mark || {}) } catch { /* ignore */ } }
      } catch (e) { setErr(errMsg(e)) }
    })()
  }, [testId]) // eslint-disable-line

  useEffect(() => { try { if (att && !att.submitted_at) localStorage.setItem(storeKey, JSON.stringify({ ans, mark })) } catch { /* ignore */ } }, [ans, mark, att, storeKey])

  const submit = useCallback(async (auto = false) => {
    if (submitted.current) return
    submitted.current = true; setBusy(true)
    const payload = Object.fromEntries(Object.entries(ans).map(([k, v]) => [k, String(v)]))
    const { data, error } = await supabase.rpc(cfg.submit, { p_test: testId, p_answers: payload })
    if (error) { submitted.current = false; setBusy(false); return toast(errMsg(error), 'err') }
    try { localStorage.removeItem(storeKey) } catch { /* ignore */ }
    toast(auto ? 'Time up! Your test was submitted.' : 'Test submitted')
    setAtt(data); await loadResult(data); setBusy(false)
  }, [ans, cfg.submit, testId, storeKey, loadResult])

  // timer
  useEffect(() => {
    if (!att || att.submitted_at || !test) return
    const end = Math.min(new Date(att.started_at).getTime() + test.duration_min * 60000, test.ends_at ? new Date(test.ends_at).getTime() : Infinity)
    const tick = () => { const s = Math.max(0, Math.floor((end - Date.now()) / 1000)); setLeft(s); if (s === 0) submit(true) }
    tick(); const id = setInterval(tick, 1000); return () => clearInterval(id)
  }, [att, test, submit])

  async function start() {
    setBusy(true)
    const { data, error } = await supabase.rpc(cfg.start, { p_test: testId })
    if (error) { setBusy(false); return toast(errMsg(error), 'err') }
    try { await loadQuestions() } catch (e) { toast(errMsg(e), 'err') }
    setAtt(data); setBusy(false)
  }

  if (err) return <div className="container narrow"><Empty icon="test" title="Can't open this test" action={<Link className="btn" to="/learn">Back to My Learning</Link>}>{err}</Empty></div>
  if (!test || att === undefined) return <Spinner label="Loading test…" />
  const back = cfg.back(test)

  /* ---------- Result ---------- */
  if (result) {
    const a = result.attempt; const s = result.summary || {}
    const total = qs.length * Number(test.marks_correct)
    return (
      <div className="test-shell">
        <TestBar title={test.title} back={back} />
        <div className="container narrow">
          <div className="result-card">
            <span className="eyebrow">Your result</span>
            <div className="score-ring"><b>{Number(a.score)}</b><span>/ {total}</span></div>
            <div className="result-stats">
              <div className="ok"><b>{a.correct}</b><span>Correct</span></div>
              <div className="bad"><b>{a.wrong}</b><span>Wrong</span></div>
              <div><b>{a.skipped}</b><span>Skipped</span></div>
              {s.my_rank != null && <div><b>#{s.my_rank}</b><span>Rank of {s.participants}</span></div>}
            </div>
            {s.participants > 0 && <p className="muted sm">Topper: {Number(s.topper)} · Average: {Number(s.average)}</p>}
          </div>
          <h2 className="mt-l">Solutions</h2>
          <div className="stack">
            {qs.map((q, i) => {
              const key = result.keys[q.id]; const mine = a.answers?.[q.id]
              const mineIdx = mine === undefined || mine === '' ? null : Number(mine)
              return (
                <div key={q.id} className="card pad sol">
                  <div className="row-ic gap"><b>Q{i + 1}.</b>{mineIdx === null ? <span className="pill">Skipped</span> : mineIdx === key?.correct ? <span className="pill green">Correct</span> : <span className="pill red">Wrong</span>}</div>
                  <p className="pre q-text">{q.question}</p>
                  <div className="opts">
                    {q.options.map((o, k) => (
                      <div key={k} className={'opt static' + (k === key?.correct ? ' right' : '') + (k === mineIdx && k !== key?.correct ? ' wrong' : '')}>
                        <span className="opt-l">{L[k]}</span><span>{o}</span>
                      </div>
                    ))}
                  </div>
                  {key?.explanation && <div className="explain"><b>Explanation:</b> {key.explanation}</div>}
                </div>
              )
            })}
          </div>
          <Link to={back} className="btn block mt-l">Back</Link>
        </div>
      </div>
    )
  }

  /* ---------- Intro ---------- */
  if (!att) {
    const st = testState(test, null)
    return (
      <div className="test-shell">
        <TestBar title={test.title} back={back} />
        <div className="container narrow">
          <div className="card pad-l intro">
            <div className="ticon big"><Icon name="test" size={30} /></div>
            <h1>{test.title}</h1>
            <div className="intro-grid">
              <div><span>Duration</span><b>{test.duration_min} min</b></div>
              <div><span>Correct</span><b>+{Number(test.marks_correct)}</b></div>
              <div><span>Wrong</span><b>−{Number(test.marks_wrong)}</b></div>
              {test.ends_at && <div><span>Closes</span><b>{fmtDateTime(test.ends_at)}</b></div>}
            </div>
            {(test.instructions || test.syllabus) && <p className="pre muted">{test.instructions || test.syllabus}</p>}
            <ul className="ticks sm">
              <li><Icon name="clock" size={16} /> The timer starts as soon as you begin and can't be paused.</li>
              <li><Icon name="check" size={16} /> Your answers are saved on this device as you go.</li>
              <li><Icon name="test" size={16} /> The test auto-submits when time runs out.</li>
            </ul>
            {st.can === 'start' ? <button className="btn lg block" onClick={start} disabled={busy}>{busy ? 'Starting…' : 'Start test'}</button>
              : <div className="alert">{st.label}</div>}
          </div>
        </div>
      </div>
    )
  }

  /* ---------- Attempt ---------- */
  if (!qs.length) return <div className="container narrow"><Empty icon="test" title="This test has no questions yet" action={<Link className="btn" to={back}>Back</Link>} /></div>
  const q = qs[cur]
  const answered = Object.keys(ans).length
  const mm = left == null ? '--' : String(Math.floor(left / 60)).padStart(2, '0')
  const ss = left == null ? '--' : String(left % 60).padStart(2, '0')
  return (
    <div className="test-shell">
      <div className="test-top">
        <div className="container test-top-in">
          <b className="clamp1">{test.title}</b>
          <span className={'timer' + (left != null && left < 120 ? ' low' : '')}><Icon name="clock" size={18} /> {mm}:{ss}</span>
          <button className="btn sm" onClick={() => { if (window.confirm(`Submit test? You answered ${answered} of ${qs.length}.`)) submit() }} disabled={busy}>Submit</button>
        </div>
      </div>
      <div className="container test-body">
        <div className="qpanel card pad">
          <div className="row-ic between"><b>Question {cur + 1} of {qs.length}</b>{q.chapter && <span className="pill">{q.chapter}</span>}</div>
          <p className="pre q-text">{q.question}</p>
          {q.image_url && <img src={q.image_url} alt="" className="q-img" />}
          <div className="opts">
            {q.options.map((o, k) => (
              <button key={k} className={'opt' + (String(ans[q.id]) === String(k) ? ' sel' : '')} onClick={() => setAns({ ...ans, [q.id]: k })}>
                <span className="opt-l">{L[k]}</span><span>{o}</span>
              </button>
            ))}
          </div>
          <div className="qnav">
            <button className="btn ghost sm" disabled={cur === 0} onClick={() => setCur(cur - 1)}><Icon name="back" size={16} /> Prev</button>
            <button className="btn ghost sm" onClick={() => { const n = { ...ans }; delete n[q.id]; setAns(n) }}>Clear</button>
            <button className={'btn ghost sm' + (mark[q.id] ? ' marked' : '')} onClick={() => setMark({ ...mark, [q.id]: !mark[q.id] })}>{mark[q.id] ? 'Marked' : 'Mark for review'}</button>
            <button className="btn sm" disabled={cur === qs.length - 1} onClick={() => setCur(cur + 1)}>Next <Icon name="chev" size={16} /></button>
          </div>
        </div>
        <aside className="palette card pad">
          <b>Questions</b>
          <div className="pal-grid">
            {qs.map((x, i) => (
              <button key={x.id} className={'pal' + (i === cur ? ' cur' : '') + (ans[x.id] !== undefined ? ' done' : '') + (mark[x.id] ? ' mk' : '')} onClick={() => setCur(i)}>{i + 1}</button>
            ))}
          </div>
          <div className="legend sm muted"><span><i className="lg done" />Answered</span><span><i className="lg mk" />Marked</span><span><i className="lg" />Not answered</span></div>
          <p className="sm"><b>{answered}</b> of {qs.length} answered</p>
        </aside>
      </div>
    </div>
  )
}

function TestBar({ title, back }) {
  return (
    <div className="test-top">
      <div className="container test-top-in">
        <Link to={back} className="icon-btn" aria-label="Back"><Icon name="back" /></Link>
        <b className="clamp1">{title}</b>
        <Logo height={20} />
      </div>
    </div>
  )
}
