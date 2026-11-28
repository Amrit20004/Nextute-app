import { useState } from 'react'
import { Link, go, supabase, useAuth, useQuery } from '../lib.jsx'
import { Icon, Spinner } from '../components/ui.jsx'
import { CourseCard, INST_COLS, InstituteCard } from '../components/cards.jsx'
import { MyMentorship } from './Mentors.jsx'

const EXAMS = ['JEE', 'NEET', 'Foundation', 'Boards', 'NDA', 'SSC', 'Banking']

export default function Home() {
  const { user, profile, role } = useAuth()
  const [q, setQ] = useState('')
  const inst = useQuery(() => supabase.from('institutes').select(INST_COLS).eq('status', 'approved')
    .order('is_featured', { ascending: false }).order('rating', { ascending: false }).limit(6))
  const courses = useQuery(() => supabase.from('courses').select('*').eq('is_active', true).order('created_at', { ascending: false }).limit(4))
  const stats = useQuery(() => supabase.rpc('platform_stats'))

  const first = (profile?.full_name || '').split(' ')[0]
  return (
    <>
      <section className="hero">
        <div className="container hero-in">
          <div className="hero-copy">
            <span className="eyebrow">{user ? `Hi ${first || 'there'} 👋` : 'Patna · Bihar · and growing'}</span>
            <h1>Find the right institute.<br /><span className="grad">Learn smarter with Nextute.</span></h1>
            <p className="lead">Discover trusted local coaching institutes, explore Nextute courses, and access your lectures, notes and tests in one app.</p>
            <form className="searchbar" onSubmit={(e) => { e.preventDefault(); go('/explore?q=' + encodeURIComponent(q)) }}>
              <Icon name="search" />
              <input value={q} onChange={(e) => setQ(e.target.value)} placeholder="Search institutes, area or exam (e.g. NEET Boring Road)" aria-label="Search" />
              <button className="btn">Search</button>
            </form>
            <div className="chips mt">
              {EXAMS.map((e) => <Link key={e} to={'/explore?exam=' + e} className="chip-link">{e}</Link>)}
            </div>
          </div>
          <div className="hero-art" aria-hidden="true">
            <div className="hero-card a"><Icon name="pin" /><div><b>{stats.data?.institutes ?? '—'}</b><span>Institutes listed</span></div></div>
            <div className="hero-card b"><Icon name="users" /><div><b>{stats.data?.students ?? '—'}</b><span>Students on Nextute</span></div></div>
            <div className="hero-card c"><Icon name="spark" /><div><b>500+</b><span>Students mentored · 3000+ sessions</span></div></div>
          </div>
        </div>
      </section>

      <div className="container">
        {role === 'institute' && (
          <div className="banner">
            <div><h3>Manage your institute</h3><p className="muted">Lectures, notes, lecture planner, tests and student enquiries.</p></div>
            <Link to="/dashboard" className="btn">Open dashboard</Link>
          </div>
        )}
        {role === 'student' && (
          <div className="quick">
            <Link to="/learn" className="quick-a"><Icon name="book" /><span>My Learning</span></Link>
            <Link to="/explore" className="quick-a"><Icon name="search" /><span>Find institutes</span></Link>
            <Link to="/courses" className="quick-a"><Icon name="play" /><span>Courses</span></Link>
            <Link to="/mentorship" className="quick-a"><Icon name="spark" /><span>Mentorship</span></Link>
          </div>
        )}

        {role === 'student' && <MyMentorship />}

        <section className="section">
          <div className="section-head"><h2>Top institutes near you</h2><Link to="/explore" className="more">See all <Icon name="chev" size={16} /></Link></div>
          {inst.loading ? <Spinner /> : (
            <div className="grid-cards">{(inst.data || []).map((i) => <InstituteCard key={i.id} i={i} />)}</div>
          )}
        </section>

        {(courses.data || []).length > 0 && (
          <section className="section">
            <div className="section-head"><h2>Courses on Nextute</h2><Link to="/courses" className="more">All courses <Icon name="chev" size={16} /></Link></div>
            <div className="grid-cards">{courses.data.map((c) => <CourseCard key={c.slug} c={c} />)}</div>
          </section>
        )}

        {role !== 'institute' && role !== 'admin' && (
          <section className="section">
            <div className="promo">
              <div>
                <span className="eyebrow light">1:1 Mentorship</span>
                <h2>Get guided by IIT & AIIMS mentors</h2>
                <p>Mentorship given to 500+ students across 3000+ sessions. One-on-one from ₹999/month or group from ₹349/month.</p>
              </div>
              <Link to="/mentorship" className="btn white">Know more</Link>
            </div>
          </section>
        )}

        {!user && (
          <section className="section">
            <div className="banner">
              <div><h3>Run a coaching institute?</h3><p className="muted">List it free on Nextute and manage tests, lectures, notes and your lecture planner from one dashboard.</p></div>
              <Link to="/signup?as=institute" className="btn">List your institute</Link>
            </div>
          </section>
        )}
      </div>
    </>
  )
}
