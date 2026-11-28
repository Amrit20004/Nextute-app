// Nextute payments: Razorpay orders + verification for course enrolments and mentorship.
// Secrets (Supabase → Edge Functions → Secrets): RAZORPAY_KEY_ID, RAZORPAY_KEY_SECRET
import { createClient } from 'npm:@supabase/supabase-js@2.45.4'

const KEY_ID = Deno.env.get('RAZORPAY_KEY_ID') ?? ''
const KEY_SECRET = Deno.env.get('RAZORPAY_KEY_SECRET') ?? ''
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

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: cors })
  if (req.method !== 'POST') return fail('Method not allowed', 405)
  try {
    const jwt = (req.headers.get('Authorization') || '').replace(/^Bearer\s+/i, '')
    const { data: { user } } = await admin.auth.getUser(jwt)
    if (!user) return fail('Please log in again.', 401)
    const { data: profile } = await admin.from('profiles').select('*').eq('id', user.id).single()
    const b = await req.json().catch(() => ({}))

    if (b.action === 'order') {
      if (!KEY_ID || !KEY_SECRET) return fail('Online payment is being set up. Please try again shortly or call 7870730626.', 503)
      if (profile?.role && profile.role !== 'student') return fail('Please use a student account to buy.', 403)
      const name = String(b.name || profile?.full_name || '').trim().slice(0, 80)
      const phone = String(b.phone || profile?.phone || '').replace(/\D/g, '').slice(-10)
      if (!name) return fail('Please enter your name.')
      if (phone.length !== 10) return fail('Please enter a valid 10-digit mobile number.')
      const prefill = { name, contact: phone, email: user.email }

      if (b.kind === 'course') {
        const { data: course } = await admin.from('courses').select('slug,title,price,is_active').eq('slug', String(b.course || '')).maybeSingle()
        if (!course || !course.is_active) return fail('This course is not open for enrolment.', 404)
        const { data: paid } = await admin.from('course_enrollments').select('id').eq('user_id', user.id).eq('course_slug', course.slug).eq('status', 'paid').maybeSingle()
        if (paid) return fail('You are already enrolled in this course.')
        const order = await createOrder(course.price, `crs_${course.slug}_${Date.now()}`, { kind: 'course', course: course.slug, user: user.id })
        const { error } = await admin.from('course_enrollments').insert({ user_id: user.id, course_slug: course.slug, amount: course.price, status: 'created', razorpay_order_id: order.id, name, phone, email: user.email })
        if (error) throw error
        return json({ key_id: KEY_ID, order_id: order.id, amount: order.amount, currency: 'INR', title: course.title, description: 'Course enrolment', prefill })
      }

      if (b.kind === 'mentorship') {
        const plan = b.plan === 'group' ? 'group' : 'one_on_one'
        const { data: m } = await admin.from('mentors').select('*').eq('id', String(b.mentor_id || '')).maybeSingle()
        if (!m || !m.is_active) return fail('This mentor is not available right now.', 404)
        if (plan === 'group' && !m.offers_group) return fail('Group mentorship is not offered by this mentor.')
        if (plan === 'one_on_one' && !m.offers_one_on_one) return fail('One-on-one mentorship is not offered by this mentor.')
        const amount = plan === 'group' ? m.price_group : m.price_one_on_one
        const order = await createOrder(amount, `mnt_${plan}_${Date.now()}`, { kind: 'mentorship', mentor: m.id, plan, user: user.id })
        const { error } = await admin.from('mentorship_subscriptions').insert({
          user_id: user.id, mentor_id: m.id, plan, amount, status: 'created', razorpay_order_id: order.id,
          student_name: name, student_phone: phone, student_email: user.email,
          class_level: String(b.class_level || profile?.class_level || '').slice(0, 40) || null, goal: String(b.goal || '').slice(0, 500) || null,
        })
        if (error) throw error
        return json({ key_id: KEY_ID, order_id: order.id, amount: order.amount, currency: 'INR',
          title: `${plan === 'group' ? 'Group' : 'One-on-one'} mentorship with ${m.name}`, description: `Mentorship ${m.duration_label}`, prefill })
      }
      return fail('Unknown purchase type.')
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
        return json({ status: 'paid', kind: 'course', course: enr.course_slug })
      }
      const { data: sub } = await admin.from('mentorship_subscriptions').select('*, mentors(name,duration_days)').eq('razorpay_order_id', orderId).eq('user_id', user.id).maybeSingle()
      if (sub) {
        if (sub.status !== 'active') {
          // renewals extend from the end of the current active period with the same mentor & plan
          const { data: cur } = await admin.from('mentorship_subscriptions').select('ends_at').eq('user_id', user.id).eq('mentor_id', sub.mentor_id).eq('plan', sub.plan).eq('status', 'active').order('ends_at', { ascending: false }).limit(1).maybeSingle()
          const start = cur?.ends_at && new Date(cur.ends_at) > new Date() ? new Date(cur.ends_at) : new Date()
          const end = new Date(start.getTime() + (sub.mentors?.duration_days || 30) * 86400000)
          await admin.from('mentorship_subscriptions').update({ status: 'active', razorpay_payment_id: paymentId, starts_at: start.toISOString(), ends_at: end.toISOString() }).eq('id', sub.id)
          await admin.from('support_tickets').insert({
            user_id: user.id, name: sub.student_name, email: sub.student_email, phone: sub.student_phone, category: 'Mentorship purchase',
            subject: `New ${sub.plan === 'group' ? 'group' : 'one-on-one'} mentorship ₹${sub.amount} – ${sub.mentors?.name}`,
            message: `Student: ${sub.student_name} (${sub.student_phone}, ${sub.student_email})\nClass: ${sub.class_level || '-'}\nGoal: ${sub.goal || '-'}\nPayment: ${paymentId}`,
          })
        }
        return json({ status: 'paid', kind: 'mentorship', mentor_id: sub.mentor_id })
      }
      return fail('Order not found.', 404)
    }
    return fail('Unknown action.')
  } catch (e) {
    console.error(e)
    return fail((e as Error).message || 'Something went wrong', 500)
  }
})
