import { useMemo, useState } from 'react'
import { supabase, useQuery } from '../lib.jsx'
import { Empty, ErrorBox, Icon, Spinner, Tabs } from '../components/ui.jsx'
import { CourseCard, INST_COLS, InstituteCard } from '../components/cards.jsx'

const norm = (s) => (s || '').toString().toLowerCase()

export default function Explore({ initial = {} }) {
  const [tab, setTab] = useState(initial.tab === 'courses' ? 'courses' : 'institutes')
  const [q, setQ] = useState(initial.q || '')
  const [exam, setExam] = useState(initial.exam || '')
  const [city, setCity] = useState('')
  const [mode, setMode] = useState('')
  const [sort, setSort] = useState('top')

  const inst = useQuery(() => supabase.from('institutes').select(INST_COLS).eq('status', 'approved').limit(500))
  const courses = useQuery(() => supabase.from('courses').select('*').eq('is_active', true).order('created_at', { ascending: false }))

  const all = inst.data || []
  const exams = useMemo(() => [...new Set(all.flatMap((i) => i.exams || []))].sort(), [all])
  const cities = useMemo(() => [...new Set(all.map((i) => i.city).filter(Boolean))].sort(), [all])

  const list = useMemo(() => {
    const words = norm(q).split(/\s+/).filter(Boolean)
    let r = all.filter((i) => {
      const hay = norm([i.name, i.area, i.city, i.tagline, ...(i.exams || []), ...(i.subjects || []), ...(i.classes || [])].join(' '))
      if (words.some((w) => !hay.includes(w))) return false
      if (exam && !(i.exams || []).some((e) => norm(e).includes(norm(exam)))) return false
      if (city && i.city !== city) return false
      if (mode && i.mode !== mode) return false
      return true
    })
    const by = {
      top: (a, b) => (b.is_featured - a.is_featured) || (b.rating - a.rating) || (b.review_count - a.review_count),
      fee: (a, b) => (a.fee_min ?? 1e9) - (b.fee_min ?? 1e9),
      reviews: (a, b) => b.review_count - a.review_count,
      name: (a, b) => a.name.localeCompare(b.name),
    }[sort]
    return r.sort(by)
  }, [all, q, exam, city, mode, sort])

  const clist = (courses.data || []).filter((c) => !q || norm(c.title + ' ' + c.mentor_name).includes(norm(q)))

  return (
    <div className="container">
      <div className="explore-head">
        <h1>Explore</h1>
        <div className="searchbar compact">
          <Icon name="search" />
          <input value={q} onChange={(e) => setQ(e.target.value)} placeholder="Search by name, area, exam or subject" aria-label="Search" />
        </div>
      </div>
      <Tabs value={tab} onChange={setTab} tabs={[{ id: 'institutes', label: 'Institutes', icon: 'pin' }, { id: 'courses', label: 'Courses', icon: 'play' }]} />

      {tab === 'institutes' && (
        <>
          <div className="filters">
            <select value={exam} onChange={(e) => setExam(e.target.value)} aria-label="Exam">
              <option value="">All exams</option>
              {[...new Set([...exams, ...(exam ? [exam] : [])])].map((e) => <option key={e}>{e}</option>)}
            </select>
            <select value={city} onChange={(e) => setCity(e.target.value)} aria-label="City">
              <option value="">All cities</option>{cities.map((c) => <option key={c}>{c}</option>)}
            </select>
            <select value={mode} onChange={(e) => setMode(e.target.value)} aria-label="Mode">
              <option value="">Any mode</option><option>Offline</option><option>Online</option><option>Hybrid</option>
            </select>
            <select value={sort} onChange={(e) => setSort(e.target.value)} aria-label="Sort">
              <option value="top">Top rated</option><option value="reviews">Most reviewed</option><option value="fee">Lowest fee</option><option value="name">A–Z</option>
            </select>
            {(exam || city || mode || q) && <button className="btn ghost sm" onClick={() => { setExam(''); setCity(''); setMode(''); setQ('') }}>Clear</button>}
          </div>
          <ErrorBox error={inst.error} />
          {inst.loading ? <Spinner /> : list.length === 0 ? (
            <Empty icon="search" title="No institutes match">Try a different area or exam.</Empty>
          ) : (
            <>
              <p className="muted sm mb">{list.length} institute{list.length > 1 ? 's' : ''}</p>
              <div className="grid-cards">{list.map((i) => <InstituteCard key={i.id} i={i} />)}</div>
            </>
          )}
        </>
      )}

      {tab === 'courses' && (
        courses.loading ? <Spinner /> : clist.length === 0 ? <Empty icon="play" title="No courses yet" /> :
          <div className="grid-cards mt">{clist.map((c) => <CourseCard key={c.slug} c={c} />)}</div>
      )}
    </div>
  )
}
