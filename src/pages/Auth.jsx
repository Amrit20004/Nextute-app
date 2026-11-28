import { useEffect, useState } from 'react'
import { SUPABASE_URL, errMsg, go, supabase, toast, useAuth } from '../lib.jsx'
import { Field, Icon, Logo, Modal } from '../components/ui.jsx'
import '../auth.css'
import { NATIVE_REDIRECT, isNative, openOAuth, platform } from '../native.js'

const CLASSES = ['Class 6', 'Class 7', 'Class 8', 'Class 9', 'Class 10', 'Class 11', 'Class 12', '12th Pass (Dropper)', 'Graduate', 'Other']
const INTENT_KEY = 'nx-signup-intent'

function GoogleIcon() {
  return (
    <svg width="18" height="18" viewBox="0 0 48 48" aria-hidden="true">
      <path fill="#FFC107" d="M43.6 20.5H42V20H24v8h11.3C33.7 32.7 29.2 36 24 36c-6.6 0-12-5.4-12-12s5.4-12 12-12c3.1 0 5.8 1.2 7.9 3.1l5.7-5.7C34 6.1 29.3 4 24 4 12.9 4 4 12.9 4 24s8.9 20 20 20 20-8.9 20-20c0-1.3-.1-2.4-.4-3.5z" />
      <path fill="#FF3D00" d="M6.3 14.7l6.6 4.8C14.7 15.1 19 12 24 12c3.1 0 5.8 1.2 7.9 3.1l5.7-5.7C34 6.1 29.3 4 24 4 16.3 4 9.7 8.3 6.3 14.7z" />
      <path fill="#4CAF50" d="M24 44c5.2 0 9.9-2 13.4-5.2l-6.2-5.2C29.2 35.1 26.7 36 24 36c-5.2 0-9.6-3.3-11.3-7.9l-6.5 5C9.5 39.6 16.2 44 24 44z" />
      <path fill="#1976D2" d="M43.6 20.5H42V20H24v8h11.3c-.8 2.2-2.2 4.2-4.1 5.6l6.2 5.2C37 39.2 44 34 44 24c0-1.3-.1-2.4-.4-3.5z" />
    </svg>
  )
}

export function AuthPage({ mode: initialMode = 'login', next, as }) {
  const { user, role: authRole, profile } = useAuth()
  const [mode, setMode] = useState(initialMode === 'signup' ? 'signup' : 'login')
  const [role, setRole] = useState(as === 'institute' ? 'institute' : 'student')
  const [f, setF] = useState({ full_name: '', phone: '', email: '', password: '', city: 'Patna', class_level: '' })
  const [busy, setBusy] = useState(false)
  const [gBusy, setGBusy] = useState(false)
  const [msg, setMsg] = useState(null)
  const [forgot, setForgot] = useState(false)
  const set = (k) => (e) => setF({ ...f, [k]: e.target.value })

  useEffect(() => { setMode(initialMode === 'signup' ? 'signup' : 'login') }, [initialMode])
  useEffect(() => {
    if (user && authRole && profile?.phone) go(next || (authRole === 'institute' ? '/dashboard' : authRole === 'admin' ? '/admin' : '/'))
  }, [user, authRole, profile?.phone, next])

  const switchMode = (m) => { setMode(m); setMsg(null); setForgot(false) }

  async function google() {
    setGBusy(true); setMsg(null)
    try { localStorage.setItem(INTENT_KEY, mode === 'signup' ? role : 'student') } catch { /* ignore */ }
    try {
      const settings = await fetch(`${SUPABASE_URL}/auth/v1/settings`, { headers: { apikey: import.meta.env.VITE_SUPABASE_ANON_KEY || 'sb_publishable_zYmw0Wmvd84y8bk5s432Zg_9nF40yBx' } }).then((r) => r.json())
      if (!settings?.external?.google) throw new Error('Google sign-in is being set up. Please use email for now.')
      const redirectTo = isNative ? NATIVE_REDIRECT : window.location.origin + '/'
      const { data, error } = await supabase.auth.signInWithOAuth({ provider: 'google', options: { redirectTo, skipBrowserRedirect: true } })
      if (error) throw error
      if (isNative) { await openOAuth(data.url); setGBusy(false) } else window.location.assign(data.url)
    } catch (err) {
      setGBusy(false)
      setMsg({ ok: false, text: errMsg(err) })
    }
  }

  async function submit(e) {
    e.preventDefault(); setBusy(true); setMsg(null)
    try {
      if (forgot) {
        const { error } = await supabase.auth.resetPasswordForEmail(f.email, { redirectTo: window.location.origin + '/' })
        if (error) throw error
        setMsg({ ok: true, text: 'Password reset link sent. Check your email inbox.' })
      } else if (mode === 'login') {
        const { error } = await supabase.auth.signInWithPassword({ email: f.email.trim(), password: f.password })
        if (error) throw error
        toast('Welcome back!')
      } else {
        if (!/^\d{10}$/.test(f.phone.replace(/\D/g, '').slice(-10))) throw new Error('Enter a valid 10-digit mobile number')
        if (f.password.length < 6) throw new Error('Password must be at least 6 characters')
        const { data, error } = await supabase.auth.signUp({
          email: f.email.trim(), password: f.password,
          options: {
            emailRedirectTo: window.location.origin + '/',
            data: { full_name: f.full_name.trim(), phone: f.phone.replace(/\D/g, '').slice(-10), role, city: f.city, class_level: role === 'student' ? f.class_level : null },
          },
        })
        if (error) throw error
        if (!data.session) setMsg({ ok: true, text: 'Account created! We sent a confirmation link to your email. Confirm it, then log in.' })
        else toast('Account created. Welcome to Nextute!')
      }
    } catch (err) { setMsg({ ok: false, text: errMsg(err) }) }
    setBusy(false)
  }

  const isSignup = mode === 'signup' && !forgot
  const showGoogle = platform !== 'ios' // iOS app: email login only (App Store rule 4.8)
  return (
    <div className="auth-wrap">
      <div className="auth-side">
        <div className="auth-side-in">
          <Logo height={34} />
          <h2>{role === 'institute' && isSignup ? 'Run your institute smarter.' : 'Find the right institute. Learn better.'}</h2>
          <ul className="auth-points">
            {role === 'institute' && isSignup ? (
              <>
                <li><Icon name="check" size={18} /> Free listing on Nextute for local students</li>
                <li><Icon name="check" size={18} /> Upload lectures and class notes</li>
                <li><Icon name="check" size={18} /> Plan lectures and run auto-graded tests</li>
              </>
            ) : (
              <>
                <li><Icon name="check" size={18} /> Compare local coaching institutes near you</li>
                <li><Icon name="check" size={18} /> Access your institute's lectures, notes & tests</li>
                <li><Icon name="check" size={18} /> 1:1 mentorship from IIT & AIIMS mentors</li>
              </>
            )}
          </ul>
        </div>
      </div>
      <div className="auth-main">
        <div className="auth-card">
          <div className="auth-brand"><Logo height={44} /></div>

          {!forgot && (
            <div className="seg auth-switch" role="tablist" aria-label="Log in or sign up">
              <button type="button" role="tab" aria-selected={mode === 'login'} className={mode === 'login' ? 'on' : ''} onClick={() => switchMode('login')}>Log in</button>
              <button type="button" role="tab" aria-selected={mode === 'signup'} className={mode === 'signup' ? 'on' : ''} onClick={() => switchMode('signup')}>Sign up</button>
            </div>
          )}

          <div>
            <h1>{forgot ? 'Reset password' : isSignup ? 'Create your account' : 'Welcome back'}</h1>
            <p className="muted">{forgot ? 'We will email you a link to set a new password.' : isSignup ? 'Join Nextute in under a minute.' : 'Log in to continue to Nextute.'}</p>
          </div>

          {isSignup && (
            <div className="seg" role="radiogroup" aria-label="Account type">
              <button type="button" className={role === 'student' ? 'on' : ''} onClick={() => setRole('student')}><Icon name="user" size={16} /> I'm a student</button>
              <button type="button" className={role === 'institute' ? 'on' : ''} onClick={() => setRole('institute')}><Icon name="grid" size={16} /> I run an institute</button>
            </div>
          )}

          {!forgot && showGoogle && (
            <>
              <button type="button" className="btn google block lg" onClick={google} disabled={gBusy}>
                <GoogleIcon /> {gBusy ? 'Opening Google…' : isSignup ? 'Sign up with Google' : 'Continue with Google'}
              </button>
              <div className="or"><span>or use email</span></div>
            </>
          )}

          <form className="stack" onSubmit={submit}>
            {isSignup && <Field label={role === 'institute' ? 'Your name (owner / admin)' : 'Full name'}><input required value={f.full_name} onChange={set('full_name')} autoComplete="name" /></Field>}
            {isSignup && <Field label="Mobile number"><input required inputMode="numeric" value={f.phone} onChange={set('phone')} placeholder="10-digit mobile" autoComplete="tel" /></Field>}
            <Field label="Email"><input required type="email" value={f.email} onChange={set('email')} autoComplete="email" /></Field>
            {!forgot && <Field label="Password"><input required type="password" value={f.password} onChange={set('password')} autoComplete={isSignup ? 'new-password' : 'current-password'} minLength={6} /></Field>}
            {isSignup && (
              <div className="grid2">
                <Field label="City"><input value={f.city} onChange={set('city')} /></Field>
                {role === 'student' && (
                  <Field label="Class"><select value={f.class_level} onChange={set('class_level')} required>
                    <option value="">Select</option>{CLASSES.map((c) => <option key={c}>{c}</option>)}
                  </select></Field>
                )}
              </div>
            )}

            {msg && <div className={'alert ' + (msg.ok ? 'ok' : 'err')}>{msg.text}</div>}
            <button className="btn block lg" disabled={busy}>{busy ? 'Please wait…' : forgot ? 'Send reset link' : isSignup ? 'Create account' : 'Log in'}</button>
          </form>

          <p className="muted sm center">By continuing you agree to our <a href="/privacy.html" target="_blank" rel="noreferrer">Privacy Policy</a>.</p>
          <div className="auth-foot">
            {mode === 'login' && !forgot && <button type="button" className="linkbtn" onClick={() => { setForgot(true); setMsg(null) }}>Forgot password?</button>}
            {forgot && <button type="button" className="linkbtn" onClick={() => { setForgot(false); setMsg(null) }}>Back to log in</button>}
            {!forgot && (mode === 'login'
              ? <span>New to Nextute? <button type="button" className="linkbtn" onClick={() => switchMode('signup')}>Create an account</button></span>
              : <span>Already have an account? <button type="button" className="linkbtn" onClick={() => switchMode('login')}>Log in</button></span>)}
          </div>
        </div>
      </div>
    </div>
  )
}

/* Shown after Google sign-in (or any account missing a mobile number) */
export function CompleteProfile() {
  const { user, profile, refresh, signOut } = useAuth()
  const intent = (() => { try { return localStorage.getItem(INTENT_KEY) } catch { return null } })()
  const [role, setRole] = useState(intent === 'institute' ? 'institute' : 'student')
  const [f, setF] = useState({ full_name: profile?.full_name || user?.user_metadata?.full_name || '', phone: '', city: profile?.city || 'Patna', class_level: profile?.class_level || '' })
  const [busy, setBusy] = useState(false)
  const set = (k) => (e) => setF({ ...f, [k]: e.target.value })
  const canPickRole = profile?.role === 'student'

  async function save(e) {
    e.preventDefault()
    const phone = f.phone.replace(/\D/g, '').slice(-10)
    if (!/^\d{10}$/.test(phone)) return toast('Enter a valid 10-digit mobile number', 'err')
    setBusy(true)
    try {
      if (canPickRole && role === 'institute') {
        const { error } = await supabase.rpc('claim_institute_role')
        if (error) throw error
      }
      const { error } = await supabase.from('profiles').update({ full_name: f.full_name.trim(), phone, city: f.city, class_level: role === 'student' ? f.class_level : null }).eq('id', user.id)
      if (error) throw error
      try { localStorage.removeItem(INTENT_KEY) } catch { /* ignore */ }
      await refresh()
      toast('Welcome to Nextute!')
      go(role === 'institute' ? '/dashboard' : '/')
    } catch (err) { toast(errMsg(err), 'err') }
    setBusy(false)
  }

  return (
    <div className="auth-wrap single">
      <div className="auth-main">
        <form className="auth-card" onSubmit={save}>
          <div className="auth-brand"><Logo height={44} /></div>
          <div>
            <h1>Complete your profile</h1>
            <p className="muted">Signed in as {user?.email}. Just a few details to finish setting up.</p>
          </div>
          {canPickRole && (
            <div className="seg" role="radiogroup" aria-label="Account type">
              <button type="button" className={role === 'student' ? 'on' : ''} onClick={() => setRole('student')}><Icon name="user" size={16} /> I'm a student</button>
              <button type="button" className={role === 'institute' ? 'on' : ''} onClick={() => setRole('institute')}><Icon name="grid" size={16} /> I run an institute</button>
            </div>
          )}
          <Field label="Full name"><input required value={f.full_name} onChange={set('full_name')} autoComplete="name" /></Field>
          <Field label="Mobile number"><input required inputMode="numeric" value={f.phone} onChange={set('phone')} placeholder="10-digit mobile" autoComplete="tel" /></Field>
          <div className="grid2">
            <Field label="City"><input value={f.city} onChange={set('city')} /></Field>
            {role === 'student' && (
              <Field label="Class"><select value={f.class_level} onChange={set('class_level')} required>
                <option value="">Select</option>{CLASSES.map((c) => <option key={c}>{c}</option>)}
              </select></Field>
            )}
          </div>
          <button className="btn block lg" disabled={busy}>{busy ? 'Saving…' : 'Continue'}</button>
          <button type="button" className="linkbtn" onClick={signOut}>Use a different account</button>
        </form>
      </div>
    </div>
  )
}

export function Splash() {
  return <div className="splash"><Logo height={48} /><div className="spinner" /></div>
}

export function ResetPasswordModal() {
  const { setRecovery } = useAuth()
  const [pw, setPw] = useState('')
  const [busy, setBusy] = useState(false)
  async function save(e) {
    e.preventDefault(); setBusy(true)
    const { error } = await supabase.auth.updateUser({ password: pw })
    setBusy(false)
    if (error) return toast(errMsg(error), 'err')
    toast('Password updated'); setRecovery(false)
  }
  return (
    <Modal open title="Set a new password" onClose={() => setRecovery(false)}>
      <form onSubmit={save} className="stack">
        <Field label="New password"><input type="password" minLength={6} required value={pw} onChange={(e) => setPw(e.target.value)} /></Field>
        <button className="btn" disabled={busy}>{busy ? 'Saving…' : 'Update password'}</button>
      </form>
    </Modal>
  )
}
