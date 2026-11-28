import { useEffect, useState } from 'react'
import { BRAND, Link } from '../lib.jsx'

export const Logo = ({ height = 30 }) => (
  <img src={`${BRAND}/logo-wordmark.png`} alt="Nextute" style={{ height, width: 'auto', display: 'block' }} />
)

const paths = {
  search: 'M21 21l-4.3-4.3M10.5 18a7.5 7.5 0 1 1 0-15 7.5 7.5 0 0 1 0 15z',
  home: 'M3 10.5 12 3l9 7.5V21h-6v-6H9v6H3z',
  book: 'M4 5a2 2 0 0 1 2-2h14v16H6a2 2 0 0 0-2 2zm0 0v16M8 7h8',
  user: 'M12 12a4 4 0 1 0 0-8 4 4 0 0 0 0 8zm-8 9a8 8 0 0 1 16 0',
  grid: 'M4 4h7v7H4zM13 4h7v7h-7zM4 13h7v7H4zM13 13h7v7h-7z',
  star: 'M12 3l2.8 5.7 6.2.9-4.5 4.4 1 6.2L12 17.3 6.5 20.2l1-6.2L3 9.6l6.2-.9z',
  pin: 'M12 21s-7-6.1-7-11.5a7 7 0 0 1 14 0C19 14.9 12 21 12 21zm0-9a2.5 2.5 0 1 0 0-5 2.5 2.5 0 0 0 0 5z',
  phone: 'M5 4h4l2 5-2.5 1.5a11 11 0 0 0 5 5L15 13l5 2v4a2 2 0 0 1-2 2A16 16 0 0 1 3 6a2 2 0 0 1 2-2',
  heart: 'M12 20s-7-4.4-7-10a4 4 0 0 1 7-2.6A4 4 0 0 1 19 10c0 5.6-7 10-7 10z',
  play: 'M8 5v14l11-7z',
  file: 'M14 3H6a1 1 0 0 0-1 1v16a1 1 0 0 0 1 1h12a1 1 0 0 0 1-1V8zm0 0v5h5',
  cal: 'M4 6h16v14H4zM4 10h16M8 3v4M16 3v4',
  test: 'M9 4h6M9 4a1 1 0 0 0-1 1v1h8V5a1 1 0 0 0-1-1M6 6h12v15H6zM9 12l2 2 4-4',
  users: 'M9 11a4 4 0 1 0 0-8 4 4 0 0 0 0 8zM2 21a7 7 0 0 1 14 0M17 11a3 3 0 1 0 0-6M22 21a6 6 0 0 0-4-5.6',
  plus: 'M12 5v14M5 12h14',
  check: 'M5 12l5 5L20 7',
  x: 'M6 6l12 12M18 6 6 18',
  chev: 'M9 6l6 6-6 6',
  back: 'M15 6l-6 6 6 6',
  shield: 'M12 3l8 3v6c0 5-3.5 8-8 9-4.5-1-8-4-8-9V6z',
  mail: 'M3 6h18v12H3zM3 7l9 6 9-6',
  logout: 'M15 4h4v16h-4M10 8l-4 4 4 4M6 12h10',
  trash: 'M4 7h16M10 11v6M14 11v6M6 7l1 13h10l1-13M9 7V4h6v3',
  edit: 'M4 20h4L19 9l-4-4L4 16zM14 6l4 4',
  chart: 'M4 20V10M10 20V4M16 20v-7M22 20H2',
  spark: 'M12 3v4M12 17v4M3 12h4M17 12h4M6 6l2.5 2.5M15.5 15.5 18 18M6 18l2.5-2.5M15.5 8.5 18 6',
  inbox: 'M3 13l3-8h12l3 8v6H3zM3 13h5l1 2h6l1-2h5',
  clock: 'M12 7v5l3 2M12 21a9 9 0 1 0 0-18 9 9 0 0 0 0 18z',
  download: 'M12 4v11M7 10l5 5 5-5M5 20h14',
  ext: 'M14 4h6v6M20 4l-9 9M18 14v6H4V6h6',
}
export function Icon({ name, size = 20, stroke = 2, fill = 'none', ...rest }) {
  return (
    <svg width={size} height={size} viewBox="0 0 24 24" fill={fill} stroke="currentColor" strokeWidth={stroke}
      strokeLinecap="round" strokeLinejoin="round" aria-hidden="true" {...rest}>
      <path d={paths[name] || ''} />
    </svg>
  )
}

export const Spinner = ({ label }) => (
  <div className="center-pad"><div className="spinner" />{label && <p className="muted">{label}</p>}</div>
)
export const Empty = ({ icon = 'inbox', title, children, action }) => (
  <div className="empty">
    <div className="empty-ic"><Icon name={icon} size={26} /></div>
    <h3>{title}</h3>
    {children && <p className="muted">{children}</p>}
    {action}
  </div>
)
export const ErrorBox = ({ error }) => error ? <div className="alert err">{error.message || String(error)}</div> : null

export function Tabs({ tabs, value, onChange }) {
  return (
    <div className="tabs" role="tablist">
      {tabs.map((t) => (
        <button key={t.id} role="tab" aria-selected={value === t.id} className={'tab' + (value === t.id ? ' on' : '')} onClick={() => onChange(t.id)}>
          {t.icon && <Icon name={t.icon} size={16} />}<span>{t.label}</span>
          {t.badge ? <span className="badge-dot">{t.badge}</span> : null}
        </button>
      ))}
    </div>
  )
}

export function Modal({ open, onClose, title, children, wide }) {
  useEffect(() => {
    if (!open) return
    const k = (e) => e.key === 'Escape' && onClose()
    window.addEventListener('keydown', k); document.body.style.overflow = 'hidden'
    return () => { window.removeEventListener('keydown', k); document.body.style.overflow = '' }
  }, [open, onClose])
  if (!open) return null
  return (
    <div className="modal-bg" onMouseDown={(e) => e.target === e.currentTarget && onClose()}>
      <div className={'modal' + (wide ? ' wide' : '')} role="dialog" aria-modal="true">
        <div className="modal-head"><h3>{title}</h3><button className="icon-btn" onClick={onClose} aria-label="Close"><Icon name="x" /></button></div>
        <div className="modal-body">{children}</div>
      </div>
    </div>
  )
}

export function Field({ label, hint, children, full }) {
  return <label className={'field' + (full ? ' full' : '')}><span className="lbl">{label}</span>{children}{hint && <span className="hint">{hint}</span>}</label>
}

export function Pill({ children, tone = '' }) { return <span className={'pill ' + tone}>{children}</span> }

export const Stars = ({ value = 0 }) => (
  <span className="stars" aria-label={`${value} out of 5`}>
    {[1, 2, 3, 4, 5].map((i) => <Icon key={i} name="star" size={14} fill={i <= Math.round(value) ? 'currentColor' : 'none'} />)}
  </span>
)

export function PageHead({ title, sub, back, actions }) {
  return (
    <div className="page-head">
      <div className="ph-left">
        {back && <Link to={back} className="icon-btn" aria-label="Back"><Icon name="back" /></Link>}
        <div><h1>{title}</h1>{sub && <p className="muted">{sub}</p>}</div>
      </div>
      {actions && <div className="ph-actions">{actions}</div>}
    </div>
  )
}

export function Confirm({ text, onYes, children, className = 'btn ghost sm' }) {
  const [ask, setAsk] = useState(false)
  if (!ask) return <button className={className} onClick={() => setAsk(true)}>{children}</button>
  return (
    <span className="confirm">
      <span className="muted sm">{text || 'Sure?'}</span>
      <button className="btn danger sm" onClick={() => { setAsk(false); onYes() }}>Yes</button>
      <button className="btn ghost sm" onClick={() => setAsk(false)}>No</button>
    </span>
  )
}
