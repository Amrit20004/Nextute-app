import { createContext, useContext, useEffect, useState } from 'react'
import { errMsg, fmtDateTime, fromLocalInput, supabase, toLocalInput, toast, useQuery } from '../lib.jsx'
import { Confirm, Empty, Field, Icon, Modal, Pill, Spinner, Tabs } from '../components/ui.jsx'

const L = 'ABCDEFGH'

const Cfg = createContext(null)
// Institute tests (default) or Nextute course tests share this editor
export const instTestsCfg = (inst) => ({
  tests: 'inst_tests', q: 'inst_test_questions', keys: 'inst_test_keys', att: 'inst_test_attempts',
  ownerCol: 'institute_id', ownerVal: inst.id, hasSubject: true, notesCol: 'instructions',
  results: async (testId) => supabase.rpc('inst_test_results', { p_test: testId }),
})
export const courseTestsCfg = (slug) => ({
  tests: 'course_tests', q: 'test_questions', keys: 'test_keys', att: 'test_attempts',
  ownerCol: 'course_slug', ownerVal: slug, hasSubject: false, notesCol: 'syllabus',
  results: async (testId) => {
    const { data: att, error } = await supabase.from('test_attempts').select('*').eq('test_id', testId).not('submitted_at', 'is', null).order('score', { ascending: false })
    if (error) return { error }
    const { data: enr } = await supabase.from('course_enrollments').select('user_id,name,phone').eq('course_slug', slug).eq('status', 'paid')
    const who = Object.fromEntries((enr || []).map((e) => [e.user_id, e]))
    let rank = 0, prev = null
    return { data: (att || []).map((a, i) => { if (a.score !== prev) { rank = i + 1; prev = a.score } return { ...a, rank, name: who[a.user_id]?.name || 'Student', phone: who[a.user_id]?.phone || '' } }) }
  },
})

export default function DashTests({ inst, cfg: given }) {
  const cfg = given || instTestsCfg(inst)
  return <Cfg.Provider value={cfg}><TestsHome /></Cfg.Provider>
}

function TestsHome() {
  const cfg = useContext(Cfg)
  const { data, loading, reload } = useQuery(() => supabase.from(cfg.tests).select(`*, ${cfg.q}(count), ${cfg.att}(count)`).eq(cfg.ownerCol, cfg.ownerVal).order('created_at', { ascending: false }), [cfg.tests, cfg.ownerVal])
  const [edit, setEdit] = useState(null)
  const [open, setOpen] = useState(null)

  if (open) return <TestEditor test={open} onBack={() => { setOpen(null); reload() }} onEdit={() => setEdit(open)} />
  return (
    <div>
      <div className="toolbar"><h2 className="grow">Tests</h2><button className="btn" onClick={() => setEdit({})}><Icon name="plus" size={18} /> Create test</button></div>
      {loading ? <Spinner /> : !(data || []).length ? <Empty icon="test" title="No tests yet">Create a test, add MCQs (or paste them in bulk), then publish. Students get instant auto-graded results with rank.</Empty> : (
        <div className="tlist">
          {data.map((t) => (
            <button key={t.id} className="titem click" onClick={() => setOpen(t)}>
              <div className="ticon"><Icon name="test" /></div>
              <div className="tinfo">
                <b>{t.title}</b>
                <span className="muted sm">{[t.subject, t.batch, `${t.duration_min} min`, `${t[cfg.q]?.[0]?.count || 0} questions`, `${t[cfg.att]?.[0]?.count || 0} attempts`].filter(Boolean).join(' · ')}</span>
                <span className="muted sm">{t.starts_at ? `Opens ${fmtDateTime(t.starts_at)}` : 'Opens when published'}{t.ends_at ? ` · Closes ${fmtDateTime(t.ends_at)}` : ''}</span>
              </div>
              <Pill tone={t.is_published ? 'green' : ''}>{t.is_published ? 'Published' : 'Draft'}</Pill>
            </button>
          ))}
        </div>
      )}
      <TestModal test={edit} onClose={() => setEdit(null)} onSaved={(t) => { setEdit(null); reload(); if (open) setOpen(t); else setOpen(t) }} />
    </div>
  )
}

function TestModal({ test, onClose, onSaved }) {
  const cfg = useContext(Cfg)
  const [f, setF] = useState({})
  const [busy, setBusy] = useState(false)
  useEffect(() => {
    if (!test) return
    setF({ title: test.title || '', subject: test.subject || '', batch: test.batch || '', instructions: test[cfg.notesCol] || '', duration_min: test.duration_min || 60,
      marks_correct: test.marks_correct ?? 4, marks_wrong: test.marks_wrong ?? 1, starts_at: toLocalInput(test.starts_at), ends_at: toLocalInput(test.ends_at) })
  }, [test])
  const set = (k) => (e) => setF({ ...f, [k]: e.target.value })
  async function save(e) {
    e.preventDefault(); setBusy(true)
    const row = { title: f.title, [cfg.ownerCol]: cfg.ownerVal, duration_min: Number(f.duration_min), marks_correct: Number(f.marks_correct), marks_wrong: Number(f.marks_wrong),
      starts_at: fromLocalInput(f.starts_at), ends_at: fromLocalInput(f.ends_at), [cfg.notesCol]: f.instructions || null }
    if (cfg.hasSubject) { row.subject = f.subject || null; row.batch = f.batch || null }
    const res = test?.id ? await supabase.from(cfg.tests).update(row).eq('id', test.id).select().single() : await supabase.from(cfg.tests).insert(row).select().single()
    setBusy(false)
    if (res.error) return toast(errMsg(res.error), 'err')
    toast(test?.id ? 'Test updated' : 'Test created – now add questions'); onSaved(res.data)
  }
  return (
    <Modal open={!!test} onClose={onClose} title={test?.id ? 'Test settings' : 'Create a test'}>
      <form className="form-grid" onSubmit={save}>
        <Field label="Test name" full><input required value={f.title || ''} onChange={set('title')} placeholder="e.g. Weekly Test 4 – Physics" /></Field>
        {cfg.hasSubject && <Field label="Subject"><input value={f.subject || ''} onChange={set('subject')} /></Field>}
        {cfg.hasSubject && <Field label="Batch" hint="Blank = all students"><input value={f.batch || ''} onChange={set('batch')} /></Field>}
        <Field label="Duration (min)"><input type="number" min={1} required value={f.duration_min || ''} onChange={set('duration_min')} /></Field>
        <div className="grid2">
          <Field label="+ Correct"><input type="number" step="0.25" value={f.marks_correct} onChange={set('marks_correct')} /></Field>
          <Field label="− Wrong"><input type="number" step="0.25" min={0} value={f.marks_wrong} onChange={set('marks_wrong')} /></Field>
        </div>
        <Field label="Opens at" hint="Optional"><input type="datetime-local" value={f.starts_at || ''} onChange={set('starts_at')} /></Field>
        <Field label="Closes at" hint="Optional"><input type="datetime-local" value={f.ends_at || ''} onChange={set('ends_at')} /></Field>
        <Field label={cfg.hasSubject ? 'Instructions' : 'Syllabus / instructions'} full><textarea rows={2} value={f.instructions || ''} onChange={set('instructions')} /></Field>
        <button className="btn block full" disabled={busy}>{busy ? 'Saving…' : 'Save'}</button>
      </form>
    </Modal>
  )
}

function TestEditor({ test: initial, onBack, onEdit }) {
  const cfg = useContext(Cfg)
  const [test, setTest] = useState(initial)
  const [tab, setTab] = useState('questions')
  const qs = useQuery(async () => {
    const { data: q, error } = await supabase.from(cfg.q).select('*').eq('test_id', test.id).order('position').order('created_at')
    if (error) return { error }
    const ids = q.map((x) => x.id)
    const keys = ids.length ? (await supabase.from(cfg.keys).select('*').in('question_id', ids)).data || [] : []
    const km = Object.fromEntries(keys.map((k) => [k.question_id, k]))
    return { data: q.map((x) => ({ ...x, correct: km[x.id]?.correct, explanation: km[x.id]?.explanation })) }
  }, [test.id])
  const [qEdit, setQEdit] = useState(null)
  const [bulk, setBulk] = useState(false)
  const list = qs.data || []

  useEffect(() => { setTest(initial) }, [initial])

  async function publish(v) {
    if (v && list.length === 0) return toast('Add at least one question first', 'err')
    if (v && list.some((q) => q.correct == null)) return toast('Every question needs a correct answer', 'err')
    const { data, error } = await supabase.from(cfg.tests).update({ is_published: v }).eq('id', test.id).select().single()
    if (error) return toast(errMsg(error), 'err')
    setTest(data); toast(v ? 'Test published to students' : 'Test moved to draft')
  }
  async function delQ(q) { const { error } = await supabase.from(cfg.q).delete().eq('id', q.id); if (error) toast(errMsg(error), 'err'); else qs.reload() }
  async function delTest() { const { error } = await supabase.from(cfg.tests).delete().eq('id', test.id); if (error) toast(errMsg(error), 'err'); else { toast('Test deleted'); onBack() } }

  return (
    <div>
      <div className="toolbar">
        <button className="icon-btn" onClick={onBack} aria-label="Back"><Icon name="back" /></button>
        <div className="grow"><h2>{test.title}</h2><span className="muted sm">{[test.subject, test.batch, `${test.duration_min} min`, `+${test.marks_correct} / −${test.marks_wrong}`].filter(Boolean).join(' · ')}</span></div>
        <button className="btn ghost sm" onClick={onEdit}><Icon name="edit" size={16} /> Settings</button>
        {test.is_published ? <button className="btn outline sm" onClick={() => publish(false)}>Unpublish</button> : <button className="btn sm" onClick={() => publish(true)}>Publish</button>}
      </div>
      <Tabs value={tab} onChange={setTab} tabs={[{ id: 'questions', label: `Questions (${list.length})`, icon: 'test' }, { id: 'results', label: 'Results', icon: 'chart' }]} />
      {tab === 'questions' && (
        <>
          <div className="row-ic gap mb">
            <button className="btn sm" onClick={() => setQEdit({ options: ['', '', '', ''] })}><Icon name="plus" size={16} /> Add question</button>
            <button className="btn ghost sm" onClick={() => setBulk(true)}>Paste questions in bulk</button>
            <span className="grow" />
            <Confirm text="Delete test and all results?" onYes={delTest}><Icon name="trash" size={16} /> Delete test</Confirm>
          </div>
          {qs.loading ? <Spinner /> : list.length === 0 ? <Empty icon="test" title="No questions yet">Add MCQs one by one or paste many at once.</Empty> : (
            <div className="stack">
              {list.map((q, i) => (
                <div key={q.id} className="card pad">
                  <div className="row-ic between"><b>Q{i + 1}{q.chapter ? ` · ${q.chapter}` : ''}</b>
                    <span className="row-ic gap"><button className="btn ghost sm" onClick={() => setQEdit(q)}><Icon name="edit" size={16} /></button><Confirm text="Delete?" onYes={() => delQ(q)}><Icon name="trash" size={16} /></Confirm></span></div>
                  <p className="pre q-text">{q.question}</p>
                  <div className="opts">{q.options.map((o, k) => <div key={k} className={'opt static' + (k === q.correct ? ' right' : '')}><span className="opt-l">{L[k]}</span><span>{o}</span></div>)}</div>
                  {q.correct == null && <div className="alert err mt-s">No correct answer set</div>}
                  {q.explanation && <div className="explain"><b>Explanation:</b> {q.explanation}</div>}
                </div>
              ))}
            </div>
          )}
        </>
      )}
      {tab === 'results' && <Results test={test} total={list.length * Number(test.marks_correct)} />}
      <QuestionModal test={test} q={qEdit} nextPos={list.length} onClose={() => setQEdit(null)} onSaved={() => { setQEdit(null); qs.reload() }} />
      <BulkModal test={test} open={bulk} nextPos={list.length} onClose={() => setBulk(false)} onSaved={() => { setBulk(false); qs.reload() }} />
    </div>
  )
}

function QuestionModal({ test, q, nextPos, onClose, onSaved }) {
  const cfg = useContext(Cfg)
  const [f, setF] = useState({ question: '', options: ['', '', '', ''], correct: null, chapter: '', explanation: '' })
  const [busy, setBusy] = useState(false)
  useEffect(() => { if (q) setF({ question: q.question || '', options: q.options?.length ? [...q.options] : ['', '', '', ''], correct: q.correct ?? null, chapter: q.chapter || '', explanation: q.explanation || '' }) }, [q])
  const setOpt = (k, v) => { const o = [...f.options]; o[k] = v; setF({ ...f, options: o }) }
  async function save(e) {
    e.preventDefault()
    const options = f.options.map((o) => o.trim())
    if (options.some((o) => !o)) return toast('Fill all options or remove empty ones', 'err')
    if (f.correct == null || f.correct >= options.length) return toast('Select the correct answer', 'err')
    setBusy(true)
    try {
      let id = q?.id
      const row = { question: f.question, options, chapter: f.chapter || null }
      if (id) { const { error } = await supabase.from(cfg.q).update(row).eq('id', id); if (error) throw error }
      else { const { data, error } = await supabase.from(cfg.q).insert({ ...row, test_id: test.id, position: nextPos }).select().single(); if (error) throw error; id = data.id }
      const { error: ke } = await supabase.from(cfg.keys).upsert({ question_id: id, correct: f.correct, explanation: f.explanation || null })
      if (ke) throw ke
      toast('Question saved'); onSaved()
    } catch (err) { toast(errMsg(err), 'err') }
    setBusy(false)
  }
  return (
    <Modal open={!!q} onClose={onClose} title={q?.id ? 'Edit question' : 'Add question'} wide>
      <form className="stack" onSubmit={save}>
        <Field label="Question"><textarea required rows={3} value={f.question} onChange={(e) => setF({ ...f, question: e.target.value })} /></Field>
        <div className="stack-s">
          <span className="lbl">Options – tap the circle to mark the correct answer</span>
          {f.options.map((o, k) => (
            <div key={k} className="opt-edit">
              <button type="button" className={'radio' + (f.correct === k ? ' on' : '')} onClick={() => setF({ ...f, correct: k })} aria-label={`Mark ${L[k]} correct`}>{f.correct === k ? <Icon name="check" size={14} stroke={3} /> : L[k]}</button>
              <input value={o} onChange={(e) => setOpt(k, e.target.value)} placeholder={`Option ${L[k]}`} />
              {f.options.length > 2 && <button type="button" className="icon-btn" onClick={() => setF({ ...f, options: f.options.filter((_, j) => j !== k), correct: f.correct === k ? null : f.correct > k ? f.correct - 1 : f.correct })} aria-label="Remove option"><Icon name="x" size={16} /></button>}
            </div>
          ))}
          {f.options.length < 6 && <button type="button" className="btn ghost sm" onClick={() => setF({ ...f, options: [...f.options, ''] })}><Icon name="plus" size={14} /> Add option</button>}
        </div>
        <div className="grid2">
          <Field label="Chapter (optional)"><input value={f.chapter} onChange={(e) => setF({ ...f, chapter: e.target.value })} /></Field>
          <Field label="Explanation (optional)"><input value={f.explanation} onChange={(e) => setF({ ...f, explanation: e.target.value })} /></Field>
        </div>
        <button className="btn" disabled={busy}>{busy ? 'Saving…' : 'Save question'}</button>
      </form>
    </Modal>
  )
}

export function parseBulk(text) {
  const blocks = text.replace(/\r/g, '').split(/\n\s*\n/).map((b) => b.trim()).filter(Boolean)
  const out = []; const errors = []
  blocks.forEach((b, bi) => {
    const lines = b.split('\n').map((l) => l.trim()).filter(Boolean)
    let question = []; const options = []; let correct = null; let explanation = null; let chapter = null
    for (const l of lines) {
      let m
      if ((m = l.match(/^\(?([A-Ha-h])[).:\]]\s*(.+)$/)) && !/^(ans|answer|exp)/i.test(l)) options.push(m[2])
      else if ((m = l.match(/^(?:ans|answer|correct)\s*[:\-]?\s*\(?([A-Ha-h1-8])\)?/i))) correct = /\d/.test(m[1]) ? Number(m[1]) - 1 : m[1].toUpperCase().charCodeAt(0) - 65
      else if ((m = l.match(/^(?:exp|explanation|sol|solution)\s*[:\-]\s*(.+)$/i))) explanation = m[1]
      else if ((m = l.match(/^(?:chapter|topic)\s*[:\-]\s*(.+)$/i))) chapter = m[1]
      else question.push(l.replace(/^(?:q(?:uestion)?\s*\d*\s*[.:)\-]|\d+\s*[.)])\s*/i, ''))
    }
    const qText = question.join('\n').trim()
    if (!qText || options.length < 2) errors.push(`Block ${bi + 1}: needs a question and at least 2 options`)
    else if (correct == null || correct >= options.length) errors.push(`Block ${bi + 1}: missing or invalid “Ans:” line`)
    else out.push({ question: qText, options, correct, explanation, chapter })
  })
  return { out, errors }
}

const SAMPLE = `Q1. A body moves with constant velocity. Its acceleration is
A) Zero
B) Constant non-zero
C) Increasing
D) Decreasing
Ans: A
Exp: Constant velocity means no change in velocity.

Q2. SI unit of force is
A) Joule
B) Newton
C) Watt
D) Pascal
Ans: B`

function BulkModal({ test, open, nextPos, onClose, onSaved }) {
  const cfg = useContext(Cfg)
  const [text, setText] = useState('')
  const [busy, setBusy] = useState(false)
  const { out, errors } = parseBulk(text)
  async function save() {
    if (!out.length) return
    setBusy(true)
    try {
      const { data, error } = await supabase.from(cfg.q).insert(out.map((q, i) => ({ test_id: test.id, position: nextPos + i, question: q.question, options: q.options, chapter: q.chapter }))).select('id,position')
      if (error) throw error
      const sorted = [...data].sort((a, b) => a.position - b.position)
      const { error: ke } = await supabase.from(cfg.keys).insert(sorted.map((row, i) => ({ question_id: row.id, correct: out[i].correct, explanation: out[i].explanation })))
      if (ke) throw ke
      toast(`${out.length} questions added`); setText(''); onSaved()
    } catch (err) { toast(errMsg(err), 'err') }
    setBusy(false)
  }
  return (
    <Modal open={open} onClose={onClose} title="Paste questions in bulk" wide>
      <p className="muted sm">One question per block, separated by a blank line. Options start with A) B) C) D). Add an <b>Ans:</b> line and optionally <b>Exp:</b> and <b>Chapter:</b>.</p>
      <textarea className="mono" rows={12} value={text} onChange={(e) => setText(e.target.value)} placeholder={SAMPLE} />
      <div className="row-ic gap mt-s wrap">
        <b className="sm">{out.length} question{out.length === 1 ? '' : 's'} ready</b>
        {errors.length > 0 && <span className="sm err-t">{errors.length} problem{errors.length > 1 ? 's' : ''}</span>}
        <span className="grow" />
        {!text && <button className="btn ghost sm" onClick={() => setText(SAMPLE)}>Try sample</button>}
        <button className="btn" disabled={!out.length || busy} onClick={save}>{busy ? 'Adding…' : `Add ${out.length} questions`}</button>
      </div>
      {errors.length > 0 && <ul className="sm err-t">{errors.slice(0, 5).map((e) => <li key={e}>{e}</li>)}</ul>}
    </Modal>
  )
}

function Results({ test, total }) {
  const cfg = useContext(Cfg)
  const { data, loading, error } = useQuery(() => cfg.results(test.id), [test.id])
  if (loading) return <Spinner />
  if (error) return <div className="alert err">{error.message}</div>
  const rows = data || []
  if (!rows.length) return <Empty icon="chart" title="No submissions yet">Results appear here as soon as students submit.</Empty>
  const avg = rows.reduce((s, r) => s + Number(r.score), 0) / rows.length
  function exportCsv() {
    const csv = [['Rank', 'Name', 'Phone', 'Score', 'Correct', 'Wrong', 'Skipped', 'Submitted'], ...rows.map((r) => [r.rank, r.name, r.phone, r.score, r.correct, r.wrong, r.skipped, fmtDateTime(r.submitted_at)])]
      .map((r) => r.map((x) => `"${(x ?? '').toString().replace(/"/g, '""')}"`).join(',')).join('\n')
    const a = document.createElement('a'); a.href = URL.createObjectURL(new Blob([csv], { type: 'text/csv' })); a.download = `${test.title}-results.csv`; a.click()
  }
  return (
    <div>
      <div className="stats">
        <div className="stat"><span>Submitted</span><b>{rows.length}</b></div>
        <div className="stat"><span>Topper</span><b>{Number(rows[0].score)}<small>/{total}</small></b></div>
        <div className="stat"><span>Average</span><b>{avg.toFixed(1)}</b></div>
        <button className="stat" onClick={exportCsv}><span>Export</span><b><Icon name="download" /></b></button>
      </div>
      <div className="table-wrap mt">
        <table className="table">
          <thead><tr><th>#</th><th>Student</th><th>Score</th><th>✓</th><th>✗</th><th>–</th><th>Submitted</th></tr></thead>
          <tbody>{rows.map((r) => <tr key={r.user_id}><td>{r.rank}</td><td><b>{r.name}</b><div className="muted sm">{r.phone}</div></td><td><b>{Number(r.score)}</b></td><td>{r.correct}</td><td>{r.wrong}</td><td>{r.skipped}</td><td className="sm">{fmtDateTime(r.submitted_at)}</td></tr>)}</tbody>
        </table>
      </div>
    </div>
  )
}
