import { useEffect, useRef } from 'react'
import { Link, Toaster, go, supabase, useAuth, useRoute, SUPPORT } from './lib.jsx'
import { Icon, Logo, Spinner } from './components/ui.jsx'
import { AuthPage, CompleteProfile, ResetPasswordModal, Splash } from './pages/Auth.jsx'
import Home from './pages/Home.jsx'
import Explore from './pages/Explore.jsx'
import InstituteDetail from './pages/InstituteDetail.jsx'
import { CourseList, CoursePage } from './pages/Courses.jsx'
import { MentorDetail, MentorList } from './pages/Mentors.jsx'
import MentorDash from './pages/MentorDash.jsx'
import InstituteGrowth from './pages/InstituteGrowth.jsx'
import Learn from './pages/Learn.jsx'
import Classroom from './pages/Classroom.jsx'
import TakeTest from './pages/TakeTest.jsx'
import Dashboard from './pages/Dashboard.jsx'
import Admin from './pages/Admin.jsx'
import Profile from './pages/Profile.jsx'

// Bottom/top navigation differs per role
function navItems(role) {
  const profile = { to: '/profile', label: 'Profile', icon: 'user', match: (p) => p[0] === 'profile' }
  if (role === 'institute') return [
    { to: '/dashboard', label: 'Dashboard', icon: 'grid', match: (p) => p[0] === 'dashboard' },
    { to: '/growth', label: 'Grow', icon: 'chart', match: (p) => p[0] === 'growth' },
    profile]
  if (role === 'mentor') return [
    { to: '/mentor-dashboard', label: 'Dashboard', icon: 'grid', match: (p) => p[0] === 'mentor-dashboard' },
    profile]
  if (role === 'admin') return [
    { to: '/admin', label: 'Admin', icon: 'shield', match: (p) => p[0] === 'admin' || p[0] === 'dashboard' },
    { to: '/explore', label: 'Explore', icon: 'search', match: (p) => ['explore', 'institute'].includes(p[0]) },
    { to: '/courses', label: 'Courses', icon: 'play', match: (p) => ['courses', 'course'].includes(p[0]) },
    { to: '/mentorship', label: 'Mentors', icon: 'spark', match: (p) => ['mentorship', 'mentor'].includes(p[0]) },
    profile]
  return [
    { to: '/', label: 'Home', icon: 'home', match: (p) => p.length === 0 || ['learn', 'classroom'].includes(p[0]) },
    { to: '/explore', label: 'Explore', icon: 'search', match: (p) => ['explore', 'institute'].includes(p[0]) },
    { to: '/mentorship', label: 'Mentorship', icon: 'spark', match: (p) => ['mentorship', 'mentor'].includes(p[0]) },
    { to: '/courses', label: 'Courses', icon: 'play', match: (p) => ['courses', 'course', 'test'].includes(p[0]) },
    profile]
}
const HOME = { institute: '/dashboard', mentor: '/mentor-dashboard', admin: '/admin' }

function RequireAuth({ children, roles }) {
  const { user, role, ready } = useAuth()
  const { path } = useRoute()
  useEffect(() => { if (ready && !user) go('/login?next=' + encodeURIComponent(path)) }, [ready, user, path])
  if (!ready || (user && !role)) return <Spinner />
  if (!user) return null
  if (roles && !roles.includes(role)) {
    return <div className="container narrow"><div className="card pad center"><h2>Not available for your account</h2><p className="muted">This section is for {roles.join(' / ')} accounts.</p><Link className="btn" to="/">Go home</Link></div></div>
  }
  return children
}

export default function App() {
  const { parts, query } = useRoute()
  const { user, profile, role, ready, recovery } = useAuth()
  const [p0, p1, p2] = parts
  const items = navItems(role)
  const linked = useRef(false)

  // Mentor accounts: link the login to the mentor profile admin created for this email
  useEffect(() => {
    if (!user || !profile || linked.current || !['student', 'mentor'].includes(profile.role)) return
    linked.current = true
    supabase.rpc('link_mentor_account').then(({ data }) => { if (data && profile.role !== 'mentor') window.location.reload() })
  }, [user, profile])
  // Institutes, mentors and admin start on their dashboards
  useEffect(() => { if (user && role && HOME[role] && parts.length === 0) go(HOME[role]) }, [user, role, parts.length])

  let page
  switch (p0) {
    case undefined: page = HOME[role] ? null : <Home />; break
    case 'explore': page = <Explore initial={query} />; break
    case 'institute': page = <InstituteDetail slug={p1} />; break
    case 'courses': page = <CourseList />; break
    case 'course': page = <CoursePage slug={p1} />; break
    case 'mentorship': page = <MentorList />; break
    case 'mentor': page = <MentorDetail slug={p1} />; break
    case 'mentor-dashboard': page = <RequireAuth roles={['mentor', 'admin']}><MentorDash /></RequireAuth>; break
    case 'growth': page = <RequireAuth roles={['institute']}><InstituteGrowth /></RequireAuth>; break
    case 'login': page = <AuthPage mode="login" next={query.next} />; break
    case 'signup': page = <AuthPage mode="signup" next={query.next} as={query.as} />; break
    case 'learn': page = <RequireAuth><Learn /></RequireAuth>; break
    case 'classroom': page = <RequireAuth><Classroom instituteId={p1} /></RequireAuth>; break
    case 'test': page = <RequireAuth><TakeTest kind={p1} testId={p2} /></RequireAuth>; break
    case 'dashboard': page = <RequireAuth roles={['institute', 'admin']}><Dashboard instituteId={p1} /></RequireAuth>; break
    case 'admin': page = <RequireAuth roles={['admin']}><Admin /></RequireAuth>; break
    case 'profile': page = <RequireAuth><Profile /></RequireAuth>; break
    default: page = <div className="container narrow"><div className="card pad center"><h2>Page not found</h2><Link className="btn" to="/">Go home</Link></div></div>
  }

  // Everyone must log in or sign up before using the app
  if (!ready || (user && !profile)) return <><Splash /><Toaster /></>
  if (!user) {
    const next = p0 && p0 !== 'login' && p0 !== 'signup' ? '/' + parts.join('/') : query.next
    return <><AuthPage mode={p0 === 'signup' ? 'signup' : 'login'} next={next} as={query.as} />{recovery && <ResetPasswordModal />}<Toaster /></>
  }
  // Google sign-ups (and older accounts) must add a mobile number first
  if (!profile.phone && role !== 'admin') return <><CompleteProfile /><Toaster /></>

  const fullBleed = p0 === 'test' || p0 === 'login' || p0 === 'signup'

  return (
    <div className={'app' + (fullBleed ? ' bleed' : '')}>
      {!fullBleed && (
        <header className="topbar">
          <div className="container topbar-in">
            <Link to="/" className="brand" aria-label="Nextute home"><Logo height={28} /></Link>
            <nav className="topnav">
              {items.map((it) => (
                <Link key={it.to} to={it.to} className={'topnav-a' + (it.match(parts) ? ' on' : '')}>{it.label}</Link>
              ))}
            </nav>
            <div className="topbar-right">
              {ready && !user && <><Link to="/login" className="btn ghost sm">Log in</Link><Link to="/signup" className="btn sm">Sign up</Link></>}
              {user && <Link to="/profile" className="avatar" title={profile?.full_name || user.email}>{(profile?.full_name || user.email || '?')[0].toUpperCase()}</Link>}
            </div>
          </div>
        </header>
      )}
      {profile?.is_blocked ? (
        <div className="container narrow"><div className="card pad center"><h2>Account on hold</h2><p className="muted">Please contact Nextute support at {SUPPORT.phone} or {SUPPORT.email}.</p></div></div>
      ) : <main className="main">{page}</main>}

      {!fullBleed && (
        <>
          <footer className="footer">
            <div className="container footer-in">
              <Logo height={22} />
              <span className="muted sm">© {new Date().getFullYear()} Nextute Edtech Private Limited · {SUPPORT.phone} · {SUPPORT.email}</span>
            </div>
          </footer>
          <nav className="bottomnav">
            {items.map((it) => (
              <Link key={it.to} to={it.to} className={'bn-a' + (it.match(parts) ? ' on' : '')}>
                <Icon name={it.icon} size={21} /><span>{it.label}</span>
              </Link>
            ))}
          </nav>
        </>
      )}
      {recovery && <ResetPasswordModal />}
      <Toaster />
    </div>
  )
}
