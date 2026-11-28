import { Link, fmtDate, fmtDateTime, fmtTime, supabase, useAuth, useQuery } from '../lib.jsx'
import { Empty, Icon, PageHead, Pill, Spinner } from '../components/ui.jsx'
import { INST_COLS, InstituteCard } from '../components/cards.jsx'
import { MyMentorship } from './Mentors.jsx'

export default function Learn() {
  const { user, profile } = useAuth()
  const mem = useQuery(() => supabase.from('institute_members').select('*, institutes(id,name,slug,area,city,cover_image)').eq('student_id', user.id).order('created_at', { ascending: false }), [user.id])
  const enr = useQuery(() => supabase.from('course_enrollments').select('*, courses(*)').eq('user_id', user.id).eq('status', 'paid'), [user.id])
  const approvedIds = (mem.data || []).filter((m) => m.status === 'approved').map((m) => m.institute_id)
  const plan = useQuery(() => approvedIds.length
    ? supabase.from('inst_planner').select('*, institutes(name)').in('institute_id', approvedIds).gte('starts_at', new Date(Date.now() - 3600e3).toISOString()).neq('status', 'cancelled').order('starts_at').limit(6)
    : Promise.resolve({ data: [] }), [approvedIds.join(',')])
  const saved = useQuery(() => supabase.from('shortlists').select(`institutes(${INST_COLS})`).eq('student_id', user.id), [user.id])
  const enq = useQuery(() => supabase.from('queries').select('*, institutes(name,slug)').eq('student_id', user.id).order('created_at', { ascending: false }).limit(10), [user.id])
  const ment = useQuery(() => supabase.from('mentorship_requests').select('*').eq('user_id', user.id).order('created_at', { ascending: false }), [user.id])

  if (mem.loading) return <Spinner />
  const first = (profile?.full_name || '').split(' ')[0]
  const nothing = !(mem.data || []).length && !(enr.data || []).length

  return (
    <div className="container">
      <PageHead title="My Learning" sub={first ? `Keep going, ${first}!` : null} />

      {(plan.data || []).length > 0 && (
        <section className="section-s">
          <h2>Up next</h2>
          <div className="upnext">
            {plan.data.map((x) => (
              <Link key={x.id} to={`/classroom/${x.institute_id}`} className="up-card">
                <span className="up-time">{new Date(x.starts_at).toDateString() === new Date().toDateString() ? 'Today' : fmtDate(x.starts_at)} · {fmtTime(x.starts_at)}</span>
                <b>{x.title}</b>
                <span className="muted sm">{[x.subject, x.institutes?.name].filter(Boolean).join(' · ')}</span>
              </Link>
            ))}
          </div>
        </section>
      )}

      <MyMentorship />

      <section className="section-s">
        <div className="section-head"><h2>My institutes</h2><Link to="/explore" className="more">Find & join <Icon name="chev" size={16} /></Link></div>
        {nothing ? (
          <Empty icon="book" title="You haven't joined an institute yet" action={<Link to="/explore" className="btn">Find your institute</Link>}>
            Search your coaching institute and send a join request to get its lectures, notes, planner and tests here.
          </Empty>
        ) : (
          <div className="mlist">
            {(mem.data || []).map((m) => (
              <Link key={m.id} to={m.status === 'approved' ? `/classroom/${m.institute_id}` : `/institute/${m.institutes?.slug}`} className="mitem">
                <div className="mav">{m.institutes?.cover_image ? <img src={m.institutes.cover_image} alt="" /> : (m.institutes?.name || '?')[0]}</div>
                <div className="grow">
                  <b>{m.institutes?.name}</b>
                  <span className="muted sm">{[m.institutes?.area, m.batch && `Batch ${m.batch}`].filter(Boolean).join(' · ')}</span>
                </div>
                {m.status === 'approved' ? <span className="btn sm">Open classroom</span> : <Pill tone={m.status === 'pending' ? 'amber' : 'red'}>{m.status === 'pending' ? 'Awaiting approval' : 'Not approved'}</Pill>}
              </Link>
            ))}
            {(enr.data || []).map((e) => (
              <Link key={e.id} to={`/course/${e.course_slug}`} className="mitem">
                <div className="mav course"><Icon name="play" /></div>
                <div className="grow"><b>{e.courses?.title || e.course_slug}</b><span className="muted sm">Nextute course · enrolled {fmtDate(e.paid_at || e.created_at)}</span></div>
                <span className="btn sm">Open course</span>
              </Link>
            ))}
          </div>
        )}
      </section>

      {(saved.data || []).filter((s) => s.institutes).length > 0 && (
        <section className="section-s">
          <h2>Shortlisted institutes</h2>
          <div className="grid-cards">{saved.data.filter((s) => s.institutes).map((s) => <InstituteCard key={s.institutes.id} i={s.institutes} />)}</div>
        </section>
      )}

      {((enq.data || []).length > 0 || (ment.data || []).length > 0) && (
        <section className="section-s">
          <h2>My enquiries</h2>
          <div className="card">
            {(ment.data || []).map((m) => (
              <div key={m.id} className="row-line"><div><b>Mentorship ({m.exam})</b><div className="muted sm">{fmtDateTime(m.created_at)}</div></div><Pill tone={m.status === 'new' ? 'amber' : 'green'}>{m.status === 'new' ? 'Submitted' : m.status}</Pill></div>
            ))}
            {(enq.data || []).map((q) => (
              <div key={q.id} className="row-line"><div><b>{q.institutes?.name}</b><div className="muted sm">{fmtDateTime(q.created_at)}{q.message ? ` · ${q.message.slice(0, 60)}` : ''}</div></div><Pill tone={q.status === 'new' ? 'amber' : 'green'}>{q.status}</Pill></div>
            ))}
          </div>
        </section>
      )}
    </div>
  )
}
