import { createClient } from '@supabase/supabase-js'
import { createContext, useCallback, useContext, useEffect, useState } from 'react'

export const SUPABASE_URL = import.meta.env.VITE_SUPABASE_URL || 'https://fmzujywipwbxlgmeigkp.supabase.co'
const SUPABASE_KEY = import.meta.env.VITE_SUPABASE_ANON_KEY || 'sb_publishable_zYmw0Wmvd84y8bk5s432Zg_9nF40yBx'
export const supabase = createClient(SUPABASE_URL, SUPABASE_KEY)
export const BRAND = `${SUPABASE_URL}/storage/v1/object/public/brand`
export const SUPPORT = { phone: '7870730626', email: 'admin@nextute.com', site: 'https://nextute.com' }

/* ---------------- Router (hash based: works on any static host) ---------------- */
function parse() {
  let h = window.location.hash.replace(/^#/, '') || '/'
  // Supabase auth redirects (email confirm / password reset) put tokens in the hash
  if (/access_token=|error_description=|type=recovery/.test(h)) h = '/'
  const [path, qs] = h.split('?')
  return { path, parts: path.split('/').filter(Boolean), query: Object.fromEntries(new URLSearchParams(qs || '')) }
}
export function useRoute() {
  const [r, setR] = useState(parse)
  useEffect(() => {
    const on = () => { setR(parse()); window.scrollTo(0, 0) }
    window.addEventListener('hashchange', on)
    return () => window.removeEventListener('hashchange', on)
  }, [])
  return r
}
export const go = (p) => { window.location.hash = p }
export function Link({ to, children, ...rest }) {
  return <a href={'#' + to} {...rest}>{children}</a>
}

/* ---------------- Auth ---------------- */
const AuthCtx = createContext(null)
export function AuthProvider({ children }) {
  const [session, setSession] = useState(null)
  const [profile, setProfile] = useState(null)
  const [ready, setReady] = useState(false)
  const [recovery, setRecovery] = useState(false)

  const loadProfile = useCallback(async (s) => {
    if (!s) { setProfile(null); return }
    const { data } = await supabase.from('profiles').select('*').eq('id', s.user.id).maybeSingle()
    setProfile(data || { id: s.user.id, email: s.user.email, role: 'student' })
  }, [])

  useEffect(() => {
    supabase.auth.getSession().then(async ({ data }) => {
      setSession(data.session); await loadProfile(data.session); setReady(true)
    })
    const { data: sub } = supabase.auth.onAuthStateChange((evt, s) => {
      if (evt === 'PASSWORD_RECOVERY') setRecovery(true)
      setSession(s)
      setTimeout(() => loadProfile(s), 0)
    })
    return () => sub.subscription.unsubscribe()
  }, [loadProfile])

  const value = {
    session, user: session?.user || null, profile, ready, recovery, setRecovery,
    role: profile?.role || null,
    refresh: () => loadProfile(session),
    signOut: async () => { await supabase.auth.signOut(); go('/') },
  }
  return <AuthCtx.Provider value={value}>{children}</AuthCtx.Provider>
}
export const useAuth = () => useContext(AuthCtx)

/* ---------------- Data helper ---------------- */
export function useQuery(fn, deps = []) {
  const [state, setState] = useState({ data: null, error: null, loading: true })
  const run = useCallback(async () => {
    setState((s) => ({ ...s, loading: true }))
    try {
      const res = await fn()
      if (res?.error) setState({ data: null, error: res.error, loading: false })
      else setState({ data: res?.data ?? res, error: null, loading: false })
    } catch (e) { setState({ data: null, error: e, loading: false }) }
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, deps)
  useEffect(() => { run() }, [run])
  return { ...state, reload: run }
}

/* ---------------- Toasts ---------------- */
let pushToast = () => {}
export const toast = (msg, kind = 'ok') => pushToast({ msg, kind, id: Math.random() })
export function Toaster() {
  const [items, setItems] = useState([])
  useEffect(() => {
    pushToast = (t) => {
      setItems((x) => [...x, t])
      setTimeout(() => setItems((x) => x.filter((i) => i.id !== t.id)), 3800)
    }
  }, [])
  return <div className="toasts">{items.map((t) => <div key={t.id} className={'toast ' + t.kind}>{t.msg}</div>)}</div>
}
export const errMsg = (e) => (e?.message || String(e || 'Something went wrong')).replace(/^.*?ERROR:\s*/, '')

/* ---------------- Formatting ---------------- */
export const inr = (n) => (n == null ? '' : '₹' + Number(n).toLocaleString('en-IN'))
export const fmtDate = (d) => d ? new Date(d).toLocaleDateString('en-IN', { day: 'numeric', month: 'short', year: 'numeric' }) : ''
export const fmtTime = (d) => d ? new Date(d).toLocaleTimeString('en-IN', { hour: 'numeric', minute: '2-digit' }) : ''
export const fmtDateTime = (d) => d ? `${fmtDate(d)}, ${fmtTime(d)}` : ''
export const toLocalInput = (d) => { if (!d) return ''; const x = new Date(d); x.setMinutes(x.getMinutes() - x.getTimezoneOffset()); return x.toISOString().slice(0, 16) }
export const fromLocalInput = (s) => (s ? new Date(s).toISOString() : null)
export const slugify = (s) => (s || '').toLowerCase().replace(/[^a-z0-9]+/g, '-').replace(/(^-|-$)/g, '').slice(0, 60)
export const listToArr = (s) => (s || '').split(',').map((x) => x.trim()).filter(Boolean)
export const arrToList = (a) => (a || []).join(', ')
export const youtubeId = (url) => {
  if (!url) return null
  const m = url.match(/(?:youtu\.be\/|v=|embed\/|shorts\/|live\/)([\w-]{11})/)
  return m ? m[1] : (/^[\w-]{11}$/.test(url) ? url : null)
}
export const bytes = (n) => !n ? '' : n > 1048576 ? (n / 1048576).toFixed(1) + ' MB' : Math.round(n / 1024) + ' KB'

export async function signedUrl(bucket, path, seconds = 3600) {
  const { data, error } = await supabase.storage.from(bucket).createSignedUrl(path, seconds)
  if (error) throw error
  return data.signedUrl
}
export async function uploadFile(bucket, folder, file) {
  const clean = file.name.replace(/[^\w.\-]+/g, '_')
  const path = `${folder}/${Date.now()}-${clean}`
  const { error } = await supabase.storage.from(bucket).upload(path, file, { upsert: false, contentType: file.type || undefined })
  if (error) throw error
  return path
}
