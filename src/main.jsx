import { createRoot } from 'react-dom/client'
import App from './App.jsx'
import { AuthProvider } from './lib.jsx'
import { initNative, isNative } from './native.js'
import './styles.css'

createRoot(document.getElementById('root')).render(
  <AuthProvider><App /></AuthProvider>
)

initNative()

if ('serviceWorker' in navigator && import.meta.env.PROD && !isNative) {
  window.addEventListener('load', () => navigator.serviceWorker.register('/sw.js').catch(() => {}))
}
