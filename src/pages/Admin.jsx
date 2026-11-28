import { useEffect, useState } from 'react'
import { Link, errMsg, fmtDateTime, inr, slugify, supabase, toast, useQuery } from '../lib.jsx'
import { Empty, Field, Icon, Modal, PageHead, Pill, Spinner, Tabs } from '../components/ui.jsx'
import { AdminCourses, AdminMentorSales, AdminMentors } from './AdminExtra.jsx'

export default function Admin() {
  const [tab, setTab] = useState('overview')
  const stats = useQuery(() => supabase.rpc('admin_stats'))
  const s = stats.data || {}
  return (
    <div className="container">
      <PageHead title="Nextute Admin" sub="Institutes, mentors, courses, payments and support" />
      <Tabs value={tab} onChange={setTab} tabs={[
        { id: 'overview', label: 'Overview', icon: 'chart' },
        { id: 'institutes', label: 'Institutes', icon: 'pin', badge: s.pending || 0 },
        { id: 'mentors', label: 'Mentors', icon: 'user' },
        { id: 'sales', label: 'Mentorship sales', icon: 'spark' },
        { id: 'courses', label: 'Courses', icon: 'play' },
        { id: 'mentorship', label: 'Call requests', icon: 'phone', badge: s.mentorship_new || 0 },
        { id: 'users', label: 'Users', icon: 'users' },
        { id: 'support', label: 'Support', icon: 'inbox', badge: s.tickets_open || 0 }]} />
      {tab === 'overview' && (
        stats.loading ? <Spinner /> : stats.error ? <div className="alert err">{stats.error.message}</div> : (
          <div className="stats">
            <button className="stat" onClick={() => setTab('users')}><span>Students</span><b>{s.students}</b></button>
            <button className="stat" onClick={() => setTab('institutes')}><span>Live institutes</span><b>{s.institutes}</b>{s.pending > 0 && <em>{s.pending} pending</em>}</button>
            <button className="stat" onClick={() => setTab('mentors')}><span>Active mentors</span><b>{s.mentors ?? 0}</b></button>
            <button className="stat" onClick={() => setTab('sales')}><span>Active mentorships</span><b>{s.mentorship_active ?? 0}</b><em>{inr(s.mentorship_revenue || 0)} revenue</em></button>
            <button className="stat" onClick={() => setTab('courses')}><span>Paid course enrolments</span><b>{s.enrollments}</b><em>{inr(s.course_revenue || 0)} revenue</em></button>
            <div className="stat"><span>Students in institute classrooms</span><b>{s.members}</b></div>
            <button className="stat" onClick={() => setTab('support')}><span>Open tickets</span><b>{s.tickets_open ?? 0}</b></button>
          </div>
        )
      )}
      {tab === 'institutes' && <AdminInstitutes onChange={stats.reload} />}
      {tab === 'mentorship' && <AdminMentorship onChange={stats.reload} />}
      {tab === 'mentors' && <AdminMentors />}
      {tab === 'sales' && <AdminMentorSales />}
      {tab === 'courses' && <AdminCourses />}
      {tab === 'users' && <AdminUsers />}
      {tab === 'support' && <AdminSupport />}
    </div>
  )
}

function AdminInstitutes({ onChange }) {
  const [filter, setFilter] = useState('pending')
  const { data, loading, reload } = useQuery(() => {
    let q = supabase.from('institutes').select('id,slug,name,area,city,status,is_verified,is_featured,contact_name,phone,email,created_at,rejection_reason,views,review_count').order('created_at', { ascending: false })
    if (filter !== 'all') q = q.eq('status', filter)
    return q
  }, [filter])
  const [reject, setReject] = useState(null)
  const [reason, setReason] = useState('')
  async function upd(i, patch, msg) {
    const { error } = await supabase.from('institutes').update(patch).eq('id', i.id)
    if (error) return toast(errMsg(error), 'err')
    if (msg) toast(msg); reload(); onChange?.()
  }
  return (
    <div>
      <div className="seg small mb">{['pending', 'approved', 'rejected', 'all'].map((k) => <button key={k} className={filter === k ? 'on' : ''} onClick={() => setFilter(k)}>{k[0].toUpperCase() + k.slice(1)}</button>)}</div>
      {loading ? <Spinner /> : !(data || []).length ? <Empty icon="pin" title={`No ${filter} institutes`} /> : (
        <div className="table-wrap">
          <table className="table">
            <thead><tr><th>Institute</th><th>Contact</th><th>Status</th><th>Flags</th><th /></tr></thead>
            <tbody>
              {data.map((i) => (
                <tr key={i.id}>
                  <td><Link to={`/institute/${i.slug}`}><b>{i.name}</b></Link><div className="muted sm">{i.area}, {i.city} · {fmtDateTime(i.created_at)}</div>{i.rejection_reason && <div className="sm err-t">{i.rejection_reason}</div>}</td>
                  <td className="sm">{i.contact_name}<div>{i.phone}</div><div className="muted">{i.email}</div></td>
                  <td><Pill tone={i.status === 'approved' ? 'green' : i.status === 'pending' ? 'amber' : 'red'}>{i.status}</Pill></td>
                  <td className="nowrap">
                    <label className="check"><input type="checkbox" checked={i.is_verified} onChange={(e) => upd(i, { is_verified: e.target.checked })} /> Verified</label>
                    <label className="check"><input type="checkbox" checked={i.is_featured} onChange={(e) => upd(i, { is_featured: e.target.checked })} /> Featured</label>
                  </td>
                  <td className="nowrap">
                    {i.status !== 'approved' && <button className="btn sm" onClick={() => upd(i, { status: 'approved', rejection_reason: null }, `${i.name} is now live`)}>Approve</button>}
                    {i.status !== 'rejected' && <button className="btn ghost sm" onClick={() => { setReject(i); setReason('') }}>Reject</button>}
                    <Link className="btn ghost sm" to={`/dashboard/${i.id}`} title="Open dashboard"><Icon name="grid" size={16} /></Link>
                  </td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      )}
      <Modal open={!!reject} onClose={() => setReject(null)} title={`Reject ${reject?.name}`}>
        <Field label="Reason (shown to the institute)"><textarea rows={3} value={reason} onChange={(e) => setReason(e.target.value)} placeholder="e.g. Please add full address and a contact number" /></Field>
        <button className="btn danger block" onClick={() => { upd(reject, { status: 'rejected', rejection_reason: reason || null }, 'Listing rejected'); setReject(null) }}>Reject listing</button>
      </Modal>
    </div>
  )
}

function AdminMentorship({ onChange }) {
  const [filter, setFilter] = useState('new')
  const { data, loading, reload } = useQuery(() => { let q = supabase.from('mentorship_requests').select('*').order('created_at', { ascending: false }); if (filter !== 'all') q = q.eq('status', filter); return q }, [filter])
  async function upd(r, patch) { const { error } = await supabase.from('mentorship_requests').update(patch).eq('id', r.id); if (error) toast(errMsg(error), 'err'); else { reload(); onChange?.() } }
  return (
    <div>
      <div className="seg small mb">{['new', 'contacted', 'converted', 'closed', 'all'].map((k) => <button key={k} className={filter === k ? 'on' : ''} onClick={() => setFilter(k)}>{k[0].toUpperCase() + k.slice(1)}</button>)}</div>
      {loading ? <Spinner /> : !(data || []).length ? <Empty icon="spark" title="No requests here" /> : (
        <div className="stack">
          {data.map((r) => (
            <div key={r.id} className="card pad enq">
              <div className="enq-main">
                <div className="row-ic gap wrap"><b>{r.name}</b><Pill tone="teal">{r.exam}</Pill>{r.class_level && <Pill>{r.class_level}</Pill>}<span className="muted sm">{fmtDateTime(r.created_at)}</span></div>
                <div className="sm"><a href={`tel:${r.phone}`}>{r.phone}</a>{r.email && <> · {r.email}</>}</div>
                {r.message && <p className="sm">“{r.message}”</p>}
                <input className="cell-input" defaultValue={r.admin_note || ''} placeholder="Internal note (mentor assigned, follow-up date…)" onBlur={(e) => e.target.value !== (r.admin_note || '') && upd(r, { admin_note: e.target.value })} />
              </div>
              <div className="enq-side">
                <select value={r.status} onChange={(e) => upd(r, { status: e.target.value })} aria-label="Status">{['new', 'contacted', 'converted', 'closed'].map((s) => <option key={s} value={s}>{s}</option>)}</select>
                <a className="btn sm outline" href={`https://wa.me/91${r.phone.replace(/\D/g, '').slice(-10)}`} target="_blank" rel="noreferrer">WhatsApp</a>
              </div>
            </div>
          ))}
        </div>
      )}
    </div>
  )
}

function AdminUsers() {
  const [role, setRole] = useState('')
  const [q, setQ] = useState('')
  const { data, loading, reload } = useQuery(() => { let x = supabase.from('profiles').select('*').order('created_at', { ascending: false }).limit(300); if (role) x = x.eq('role', role); return x }, [role])
  async function upd(u, patch) { const { error } = await supabase.from('profiles').update(patch).eq('id', u.id); if (error) toast(errMsg(error), 'err'); else { toast('Updated'); reload() } }
  const list = (data || []).filter((u) => !q || `${u.full_name} ${u.email} ${u.phone}`.toLowerCase().includes(q.toLowerCase()))
  return (
    <div>
      <div className="toolbar">
        <select value={role} onChange={(e) => setRole(e.target.value)} aria-label="Role"><option value="">All roles</option><option>student</option><option>institute</option><option>mentor</option><option>admin</option></select>
        <input className="search-s" placeholder="Search name, email, phone" value={q} onChange={(e) => setQ(e.target.value)} />
        <span className="muted sm">{list.length} users</span>
      </div>
      {loading ? <Spinner /> : (
        <div className="table-wrap">
          <table className="table">
            <thead><tr><th>User</th><th>Phone</th><th>City / class</th><th>Role</th><th>Status</th></tr></thead>
            <tbody>{list.map((u) => (
              <tr key={u.id}>
                <td><b>{u.full_name || '—'}</b><div className="muted sm">{u.email}</div></td>
                <td className="sm">{u.phone}</td>
                <td className="sm">{[u.city, u.class_level].filter(Boolean).join(' · ')}</td>
                <td><select value={u.role} onChange={(e) => upd(u, { role: e.target.value })}>{['student', 'institute', 'mentor', 'admin'].map((r) => <option key={r}>{r}</option>)}</select></td>
                <td><button className={'btn sm ' + (u.is_blocked ? 'danger' : 'ghost')} onClick={() => upd(u, { is_blocked: !u.is_blocked })}>{u.is_blocked ? 'Blocked' : 'Active'}</button></td>
              </tr>
            ))}</tbody>
          </table>
        </div>
      )}
    </div>
  )
}

function AdminSupport() {
  const { data, loading, reload } = useQuery(() => supabase.from('support_tickets').select('*').order('created_at', { ascending: false }).limit(200))
  async function upd(t, patch) { const { error } = await supabase.from('support_tickets').update(patch).eq('id', t.id); if (error) toast(errMsg(error), 'err'); else reload() }
  if (loading) return <Spinner />
  if (!(data || []).length) return <Empty icon="inbox" title="No support tickets" />
  return (
    <div className="stack">
      {data.map((t) => (
        <div key={t.id} className="card pad enq">
          <div className="enq-main">
            <div className="row-ic gap wrap"><b>{t.subject || t.category}</b><Pill>{t.category}</Pill><span className="muted sm">{fmtDateTime(t.created_at)}</span></div>
            <div className="sm">{t.name} · {t.phone} · {t.email}</div>
            <p className="sm pre">{t.message}</p>
            <input className="cell-input" defaultValue={t.admin_note || ''} placeholder="Admin note" onBlur={(e) => e.target.value !== (t.admin_note || '') && upd(t, { admin_note: e.target.value })} />
          </div>
          <div className="enq-side"><select value={t.status} onChange={(e) => upd(t, { status: e.target.value })}>{['open', 'in_progress', 'resolved'].map((s) => <option key={s} value={s}>{s.replace('_', ' ')}</option>)}</select></div>
        </div>
      ))}
    </div>
  )
}
