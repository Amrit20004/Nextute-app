// Nextute payments: Razorpay orders + verification for course enrolments and mentorship,
// plus Google Play billing (Android app) and user-choice-billing reporting to Google.
// Secrets (Supabase → Edge Functions → Secrets):
//   RAZORPAY_KEY_ID, RAZORPAY_KEY_SECRET
//   GOOGLE_SERVICE_ACCOUNT_JSON  (service account with access to the Play Console app)
//   PLAY_PACKAGE_NAME            (optional, default com.nextute.app)
import { createClient } from 'npm:@supabase/supabase-js@2.45.4'

const KEY_ID = Deno.env.get('RAZORPAY_KEY_ID') ?? ''
const KEY_SECRET = Deno.env.get('RAZORPAY_KEY_SECRET') ?? ''
const PACKAGE = Deno.env.get('PLAY_PACKAGE_NAME') ?? 'com.nextute.app'
const SA_JSON = Deno.env.get('GOOGLE_SERVICE_ACCOUNT_JSON') ?? ''
const admin = createClient(Deno.env.get('SUPABASE_URL')!, Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!, { auth: { persistSession: false } })

const cors = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
}
const json = (body: unknown, status = 200) => new Response(JSON.stringify(body), { status, headers: { ...cors, 'Content-Type': 'application/json' } })
const fail = (error: string, status = 400) => json({ error }, status)
const rzpAuth = () => 'Basic ' + btoa(`${KEY_ID}:${KEY_SECRET}`)

async function hmacHex(message: string, secret: string) {
  const key = await crypto.subtle.importKey('raw', new TextEncoder().encode(secret), { name: 'HMAC', hash: 'SHA-256' }, false, ['sign'])
  const sig = await crypto.subtle.sign('HMAC', key, new TextEncoder().encode(message))
  return [...new Uint8Array(sig)].map((b) => b.toString(16).padStart(2, '0')).join('')
}

async function createOrder(amountRupees: number, receipt: string, notes: Record<string, string>) {
  const r = await fetch('https://api.razorpay.com/v1/orders', {
    method: 'POST', headers: { Authorization: rzpAuth(), 'Content-Type': 'application/json' },
    body: JSON.stringify({ amount: Math.round(amountRupees * 100), currency: 'INR', receipt: receipt.slice(0, 40), notes }),
  })
  const d = await r.json()
  if (!r.ok) throw new Error(d?.error?.description || 'Could not start payment')
  return d
}

// ---------- Google Play Developer API ----------
const b64url = (data: Uint8Array | string) => {
  const bytes = typeof data === 'string' ? new TextEncoder().encode(data) : data
  let s = ''; for (const b of bytes) s += String.fromCharCode(b)
  return btoa(s).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '')
}
let cachedToken: { token: string, exp: number } | null = null
async function googleToken() {
  if (cachedToken && cachedToken.exp > Date.now() + 60_000) return cachedToken.token
  if (!SA_JSON) throw new Error('Google Play payments are being set up. Please try again shortly or call 7870730626.')
  const sa = JSON.parse(SA_JSON)
  const now = Math.floor(Date.now() / 1000)
  const header = b64url(JSON.stringify({ alg: 'RS256', typ: 'JWT' }))
  const claim = b64url(JSON.stringify({ iss: sa.client_email, scope: 'https://www.googleapis.com/auth/androidpublisher', aud: 'https://oauth2.googleapis.com/token', iat: now, exp: now + 3600 }))
  const pem = String(sa.private_key).replace(/-----[^-]+-----/g, '').replace(/\s+/g, '')
  const der = Uint8Array.from(atob(pem), (c) => c.charCodeAt(0))
  const key = await crypto.subtle.importKey('pkcs8', der, { name: 'RSASSA-PKCS1-v1_5', hash: 'SHA-256' }, false, ['sign'])
  const sig = new Uint8Array(await crypto.subtle.sign('RSASSA-PKCS1-v1_5', key, new TextEncoder().encode(`${header}.${claim}`)))
  const r = await fetch('https://oauth2.googleapis.com/token', {
    method: 'POST', headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
    body: new URLSearchParams({ grant_type: 'urn:ietf:params:oauth:grant-type:jwt-bearer', assertion: `${header}.${claim}.${b64url(sig)}` }),
  })
  const d = await r.json()
  if (!r.ok) throw new Error('Google sign-in for payments failed: ' + (d.error_description || d.error))
  cachedToken = { token: d.access_token, exp: Date.now() + d.expires_in * 1000 }
  return cachedToken.token
}
const play = `https://androidpublisher.googleapis.com/androidpublisher/v3/applications/${PACKAGE}`

async function getPlayPurchase(productId: string, token: string) {
  const r = await fetch(`${play}/purchases/products/${encodeURIComponent(productId)}/tokens/${encodeURIComponent(token)}`, { headers: { Authorization: `Bearer ${await googleToken()}` } })
  const d = await r.json()
  if (!r.ok) throw new Error(d?.error?.message || 'Could not verify the Google Play purchase')
  return d
}

// Report a Razorpay payment made through Google's user choice billing (must be within 24 hours).
async function reportExternal(table: string, row: { id: string, amount: number, external_txn_token: string | null, external_reported_at: string | null }) {
  if (!row.external_txn_token || row.external_reported_at) return
  try {
    const amountMicros = String(Math.round(row.amount * 1_000_000))
    // Prices are GST-inclusive: pre-tax = amount / 1.18, tax = the rest
    const preTax = Math.round((row.amount / 1.18) * 1_000_000)
    const r = await fetch(`${play}/externalTransactions?externalTransactionId=${encodeURIComponent('nx_' + row.id.replace(/-/g, ''))}`, {
      method: 'POST', headers: { Authorization: `Bearer ${await googleToken()}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({
        originalPreTaxAmount: { priceMicros: String(preTax), currency: 'INR' },
        originalTaxAmount: { priceMicros: String(Number(amountMicros) - preTax), currency: 'INR' },
        transactionTime: new Date().toISOString(),
        oneTimeTransaction: { externalTransactionToken: row.external_txn_token },
        userTaxAddress: { regionCode: 'IN' },
      }),
    })
    if (r.ok) await admin.from(table).update({ external_reported_at: new Date().toISOString() }).eq('id', row.id)
    else console.error('externalTransactions failed', r.status, await r.text())
  } catch (e) { console.error('externalTransactions error', e) }
}

async function activateMentorship(sub: any, userId: string, paymentRef: string, patch: Record<string, unknown>) {
  const { data: cur } = await admin.from('mentorship_subscriptions').select('ends_at').eq('user_id', userId).eq('mentor_id', sub.mentor_id).eq('plan', sub.plan).eq('status', 'active').order('ends_at', { ascending: false }).limit(1).maybeSingle()
  const start = cur?.ends_at && new Date(cur.ends_at) > new Date() ? new Date(cur.ends_at) : new Date()
  const end = new Date(start.getTime() + (sub.mentors?.duration_days || 30) * 86400000)
  await admin.from('mentorship_subscriptions').update({ status: 'active', starts_at: start.toISOString(), ends_at: end.toISOString(), ...patch }).eq('id', sub.id)
  await admin.from('support_tickets').insert({
    user_id: userId, name: sub.student_name, email: sub.student_email, phone: sub.student_phone, category: 'Mentorship purchase',
    subject: `New ${sub.plan === 'group' ? 'group' : 'one-on-one'} mentorship ₹${sub.amount} – ${sub.mentors?.name}`,
    message: `Student: ${sub.student_name} (${sub.student_phone}, ${sub.student_email})\nClass: ${sub.class_level || '-'}\nGoal: ${sub.goal || '-'}\nPayment: ${paymentRef}`,
  })
}

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: cors })
  if (req.method !== 'POST') return fail('Method not allowed', 405)
  try {
    const jwt = (req.headers.get('Authorization') || '').replace(/^Bearer\s+/i, '')
    const { data: { user } } = await admin.auth.getUser(jwt)
    if (!user) return fail('Please log in again.', 401)
    const { data: profile } = await admin.from('profiles').select('*').eq('id', user.id).single()
    const b = await req.json().catch(() => ({}))
    const extToken = b.external_txn_token ? String(b.external_txn_token).slice(0, 2000) : null

    // Validates buyer details and what is being bought. Shared by Razorpay and Google Play.
    async function prepare() {
      if (profile?.role && profile.role !== 'student') throw Object.assign(new Error('Please use a student account to buy.'), { status: 403 })
      const name = String(b.name || profile?.full_name || '').trim().slice(0, 80)
      const phone = String(b.phone || profile?.phone || '').replace(/\D/g, '').slice(-10)
      if (!name) throw new Error('Please enter your name.')
      if (phone.length !== 10) throw new Error('Please enter a valid 10-digit mobile number.')
      if (b.kind === 'course') {
        const { data: course } = await admin.from('courses').select('*').eq('slug', String(b.course || '')).maybeSingle()
        if (!course || !course.is_active) throw Object.assign(new Error('This course is not open for enrolment.'), { status: 404 })
        const { data: paid } = await admin.from('course_enrollments').select('id').eq('user_id', user!.id).eq('course_slug', course.slug).eq('status', 'paid').maybeSingle()
        if (paid) throw new Error('You are already enrolled in this course.')
        return { kind: 'course' as const, name, phone, course, amount: course.price as number, playProduct: course.play_product_id as string | null }
      }
      if (b.kind === 'mentorship') {
        const plan = b.plan === 'group' ? 'group' : 'one_on_one'
        const { data: m } = await admin.from('mentors').select('*').eq('id', String(b.mentor_id || '')).maybeSingle()
        if (!m || !m.is_active) throw Object.assign(new Error('This mentor is not available right now.'), { status: 404 })
        if (plan === 'group' && !m.offers_group) throw new Error('Group mentorship is not offered by this mentor.')
        if (plan === 'one_on_one' && !m.offers_one_on_one) throw new Error('One-on-one mentorship is not offered by this mentor.')
        return { kind: 'mentorship' as const, name, phone, m, plan, amount: (plan === 'group' ? m.price_group : m.price_one_on_one) as number,
          playProduct: (plan === 'group' ? m.play_product_group : m.play_product_one_on_one) as string | null }
      }
      throw new Error('Unknown purchase type.')
    }

    if (b.action === 'order') {
      if (!KEY_ID || !KEY_SECRET) return fail('Online payment is being set up. Please try again shortly or call 7870730626.', 503)
      let p
      try { p = await prepare() } catch (e) { return fail((e as Error).message, (e as any).status || 400) }
      const prefill = { name: p.name, contact: p.phone, email: user.email }
      const extra = extToken ? { provider: 'razorpay_app', external_txn_token: extToken } : {}

      if (p.kind === 'course') {
        const course = p.course
        const order = await createOrder(course.price, `crs_${course.slug}_${Date.now()}`, { kind: 'course', course: course.slug, user: user.id })
        const { error } = await admin.from('course_enrollments').insert({ user_id: user.id, course_slug: course.slug, amount: course.price, status: 'created', razorpay_order_id: order.id, name: p.name, phone: p.phone, email: user.email, ...extra })
        if (error) throw error
        return json({ key_id: KEY_ID, order_id: order.id, amount: order.amount, currency: 'INR', title: course.title, description: 'Course enrolment', prefill })
      }
      const m = p.m, plan = p.plan
      const order = await createOrder(p.amount, `mnt_${plan}_${Date.now()}`, { kind: 'mentorship', mentor: m.id, plan, user: user.id })
      const { error } = await admin.from('mentorship_subscriptions').insert({
        user_id: user.id, mentor_id: m.id, plan, amount: p.amount, status: 'created', razorpay_order_id: order.id,
        student_name: p.name, student_phone: p.phone, student_email: user.email,
        class_level: String(b.class_level || profile?.class_level || '').slice(0, 40) || null, goal: String(b.goal || '').slice(0, 500) || null, ...extra,
      })
      if (error) throw error
      return json({ key_id: KEY_ID, order_id: order.id, amount: order.amount, currency: 'INR',
        title: `${plan === 'group' ? 'Group' : 'One-on-one'} mentorship with ${m.name}`, description: `Mentorship ${m.duration_label}`, prefill })
    }

    if (b.action === 'verify') {
      const orderId = String(b.razorpay_order_id || ''), paymentId = String(b.razorpay_payment_id || ''), sig = String(b.razorpay_signature || '')
      if (!KEY_SECRET) return fail('Payments are not configured.', 503)
      if ((await hmacHex(`${orderId}|${paymentId}`, KEY_SECRET)) !== sig) return fail('Payment could not be verified. If money was deducted, contact us with your payment ID.')
      const r = await fetch(`https://api.razorpay.com/v1/orders/${orderId}`, { headers: { Authorization: rzpAuth() } })
      const order = await r.json()
      if (r.ok && order.status !== 'paid' && order.amount_paid < order.amount) return json({ status: 'processing' }, 202)

      const { data: enr } = await admin.from('course_enrollments').select('*').eq('razorpay_order_id', orderId).eq('user_id', user.id).maybeSingle()
      if (enr) {
        if (enr.status !== 'paid') await admin.from('course_enrollments').update({ status: 'paid', razorpay_payment_id: paymentId, paid_at: new Date().toISOString() }).eq('id', enr.id)
        await reportExternal('course_enrollments', enr)
        return json({ status: 'paid', kind: 'course', course: enr.course_slug })
      }
      const { data: sub } = await admin.from('mentorship_subscriptions').select('*, mentors(name,duration_days)').eq('razorpay_order_id', orderId).eq('user_id', user.id).maybeSingle()
      if (sub) {
        if (sub.status !== 'active') await activateMentorship(sub, user.id, paymentId, { razorpay_payment_id: paymentId })
        await reportExternal('mentorship_subscriptions', sub)
        return json({ status: 'paid', kind: 'mentorship', mentor_id: sub.mentor_id })
      }
      return fail('Order not found.', 404)
    }

    // Android app: purchase made with Google Play billing. Verify with Google, then unlock.
    if (b.action === 'play_verify') {
      const productId = String(b.product_id || ''), token = String(b.purchase_token || '')
      if (!productId || !token) return fail('Missing purchase details.')
      let p
      try { p = await prepare() } catch (e) {
        // already unlocked by an earlier call with the same token → treat as success
        const { data: done } = await admin.from(b.kind === 'course' ? 'course_enrollments' : 'mentorship_subscriptions').select('id').eq('play_purchase_token', token).maybeSingle()
        if (done) return json({ status: 'paid' })
        return fail((e as Error).message, (e as any).status || 400)
      }
      if (!p.playProduct || p.playProduct !== productId) return fail('This item is not set up for Google Play yet.')
      const g = await getPlayPurchase(productId, token)
      if (g.purchaseState !== 0) return json({ status: 'processing' }, 202) // 0 purchased, 1 cancelled, 2 pending
      const orderId = g.orderId || token.slice(0, 60)
      const common = { provider: 'google_play', play_order_id: orderId, play_purchase_token: token }

      if (p.kind === 'course') {
        const { data: dup } = await admin.from('course_enrollments').select('id,user_id').eq('play_order_id', orderId).maybeSingle()
        if (dup) return dup.user_id === user.id ? json({ status: 'paid', kind: 'course', course: p.course.slug }) : fail('This purchase is already used.')
        const { error } = await admin.from('course_enrollments').insert({ user_id: user.id, course_slug: p.course.slug, amount: p.amount, status: 'paid', paid_at: new Date().toISOString(), name: p.name, phone: p.phone, email: user.email, ...common })
        if (error) throw error
        return json({ status: 'paid', kind: 'course', course: p.course.slug })
      }
      const { data: dup } = await admin.from('mentorship_subscriptions').select('id,user_id').eq('play_order_id', orderId).maybeSingle()
      if (dup) return dup.user_id === user.id ? json({ status: 'paid', kind: 'mentorship', mentor_id: p.m.id }) : fail('This purchase is already used.')
      const { data: sub, error } = await admin.from('mentorship_subscriptions').insert({
        user_id: user.id, mentor_id: p.m.id, plan: p.plan, amount: p.amount, status: 'created',
        student_name: p.name, student_phone: p.phone, student_email: user.email,
        class_level: String(b.class_level || profile?.class_level || '').slice(0, 40) || null, goal: String(b.goal || '').slice(0, 500) || null, ...common,
      }).select('*, mentors(name,duration_days)').single()
      if (error) throw error
      await activateMentorship(sub, user.id, `Google Play ${orderId}`, {})
      return json({ status: 'paid', kind: 'mentorship', mentor_id: p.m.id })
    }
    return fail('Unknown action.')
  } catch (e) {
    console.error(e)
    return fail((e as Error).message || 'Something went wrong', 500)
  }
})
