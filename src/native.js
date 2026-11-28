// Native (Play Store / App Store) helpers. On the website these are no-ops.
import { Capacitor } from '@capacitor/core'
import { supabase } from './lib.jsx'

export const isNative = Capacitor.isNativePlatform()
export const platform = Capacitor.getPlatform() // 'web' | 'android' | 'ios'
export const NATIVE_REDIRECT = 'com.nextute.app://auth-callback'

// Google sign-in opens in the system browser and comes back to the app via this deep link
export async function openOAuth(url) {
  const { Browser } = await import('@capacitor/browser')
  await Browser.open({ url, presentationStyle: 'popover' })
}

export async function initNative() {
  if (!isNative) return
  const { App } = await import('@capacitor/app')
  App.addListener('appUrlOpen', async ({ url }) => {
    if (!url || !url.startsWith(NATIVE_REDIRECT)) return
    try { const { Browser } = await import('@capacitor/browser'); await Browser.close() } catch { /* already closed */ }
    try {
      const u = new URL(url.replace('com.nextute.app://', 'https://app.local/'))
      const code = u.searchParams.get('code')
      const frag = new URLSearchParams(u.hash.replace(/^#/, ''))
      if (code) await supabase.auth.exchangeCodeForSession(code)
      else if (frag.get('access_token')) await supabase.auth.setSession({ access_token: frag.get('access_token'), refresh_token: frag.get('refresh_token') })
    } catch (e) { console.error('OAuth return failed', e) }
    window.location.hash = '/'
  })
  // Android hardware back button: go back inside the app, exit on the first screen
  App.addListener('backButton', ({ canGoBack }) => { if (canGoBack) window.history.back(); else App.exitApp() })
  try {
    const { StatusBar, Style } = await import('@capacitor/status-bar')
    await StatusBar.setStyle({ style: Style.Light })
    if (platform === 'android') await StatusBar.setBackgroundColor({ color: '#ffffff' })
  } catch { /* plugin optional */ }
}
