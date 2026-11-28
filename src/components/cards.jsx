import { Link, inr } from '../lib.jsx'
import { Icon, Pill, Stars } from './ui.jsx'

export const INST_COLS = 'id,slug,name,tagline,area,city,cover_image,exams,subjects,classes,mode,fee_min,fee_max,rating,review_count,is_verified,is_featured,status'

export function InstituteCard({ i }) {
  const initials = (i.name || '?').split(/\s+/).map((w) => w[0]).slice(0, 2).join('').toUpperCase()
  return (
    <Link to={`/institute/${i.slug}`} className="icard">
      <div className="icard-img">
        {i.cover_image ? <img src={i.cover_image} alt="" loading="lazy" /> : <div className="icard-ph">{initials}</div>}
        {i.is_featured && <span className="ribbon">Featured</span>}
      </div>
      <div className="icard-body">
        <div className="icard-title">
          <h3>{i.name}</h3>
          {i.is_verified && <span className="verified" title="Verified by Nextute"><Icon name="check" size={12} stroke={3} /></span>}
        </div>
        <p className="muted sm row-ic"><Icon name="pin" size={14} />{[i.area, i.city].filter(Boolean).join(', ')}</p>
        {i.tagline && <p className="sm clamp2">{i.tagline}</p>}
        <div className="chips">
          {(i.exams || []).slice(0, 3).map((e) => <Pill key={e} tone="teal">{e}</Pill>)}
          {i.mode && <Pill>{i.mode}</Pill>}
        </div>
        <div className="icard-foot">
          <span className="row-ic sm">{i.review_count > 0 ? <><Stars value={i.rating} /> <b>{Number(i.rating).toFixed(1)}</b> <span className="muted">({i.review_count})</span></> : <span className="muted">New on Nextute</span>}</span>
          {i.fee_min ? <span className="sm"><b>{inr(i.fee_min)}</b>{i.fee_max && i.fee_max !== i.fee_min ? <span className="muted"> – {inr(i.fee_max)}</span> : ''}</span> : null}
        </div>
      </div>
    </Link>
  )
}

export function CourseCard({ c, enrolled }) {
  return (
    <Link to={`/course/${c.slug}`} className="ccard">
      {c.cover_image && <img src={c.cover_image} alt="" className="ccard-img" loading="lazy" />}
      <div className="ccard-top">
        <div className="chips">
          {enrolled ? <Pill tone="green">Enrolled</Pill> : <Pill tone="green">{c.batch_start ? `Starts ${c.batch_start}` : 'Open'}</Pill>}
          {c.exam && <Pill tone="teal">{c.exam}</Pill>}
        </div>
        <h3>{c.title}</h3>
        {c.mentor_name && <p className="muted sm">Mentor: {c.mentor_name}</p>}
        {c.duration_label && <p className="muted sm">{c.duration_label}{c.language ? ` · ${c.language}` : ''}</p>}
      </div>
      <div className="ccard-foot">
        <span><b className="price">{inr(c.price)}</b>{c.original_price > c.price && <s className="muted sm"> {inr(c.original_price)}</s>}</span>
        <span className="btn sm">{enrolled ? 'Continue' : 'View course'}</span>
      </div>
    </Link>
  )
}
