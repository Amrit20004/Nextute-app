// Razorpay checkout via the Supabase "payments" edge function
import { BRAND, supabase } from './lib.jsx'

function loadRazorpay() {
  return new Promise((resolve) => {
    if (window.Razorpay) return resolve(true)
    const s = document.createElement('script')
    s.src = 'https://checkout.razorpay.com/v1/checkout.js'
    s.onload = () => resolve(true)
    s.onerror = () => resolve(false)
    document.body.appendChild(s)
  })
}

async function call(body) {
  const { data, error } = await supabase.functions.invoke('payments', { body })
  if (error) {
    let msg = error.message
    try { const j = await error.context.json(); msg = j.error || msg } catch { /* keep default */ }
    throw new Error(msg)
  }
  return data
}

/** Opens Razorpay. Resolves with { status: 'paid', kind, ... } once verified. */
export async function checkout(purchase) {
  const order = await call({ action: 'order', ...purchase })
  if (!(await loadRazorpay())) throw new Error('Could not load the payment window. Check your internet connection.')
  return new Promise((resolve, reject) => {
    const rz = new window.Razorpay({
      key: order.key_id,
      order_id: order.order_id,
      amount: order.amount,
      currency: order.currency || 'INR',
      name: 'Nextute',
      description: order.title,
      image: `${BRAND}/icon-192.png`,
      prefill: order.prefill,
      theme: { color: '#0f6e7a' },
      handler: async (resp) => {
        try {
          const v = await call({ action: 'verify', ...resp })
          if (v?.status === 'processing') reject(new Error('Payment received and is being confirmed. Please refresh in a minute.'))
          else resolve(v)
        } catch (e) { reject(e) }
      },
      modal: { ondismiss: () => reject(new Error('Payment cancelled')) },
    })
    rz.on('payment.failed', (r) => reject(new Error(r?.error?.description || 'Payment failed. No money was taken.')))
    rz.open()
  })
}
