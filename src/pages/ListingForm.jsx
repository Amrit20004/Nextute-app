import { useState } from 'react'
import { arrToList, errMsg, listToArr, slugify, supabase, toast, uploadFile, useAuth } from '../lib.jsx'
import { Field, Icon } from '../components/ui.jsx'

const BLANK = {
  name: '', tagline: '', description: '', city: 'Patna', area: '', address: '', pincode: '', map_url: '',
  contact_name: '', phone: '', whatsapp: '', email: '', website: '', established_year: '',
  exams: '', classes: '', subjects: '', boards: '', facilities: '', mode: 'Offline',
  fee_min: '', fee_max: '', fee_note: '', batch_size: '', timings: '', scholarship: '', gender: 'Co-ed', cover_image: '',
}
const ARR = ['exams', 'classes', 'subjects', 'boards', 'facilities']
const NUM = ['established_year', 'fee_min', 'fee_max', 'batch_size']

export default function ListingForm({ inst, onSaved }) {
  const { user, profile } = useAuth()
  const init = inst ? Object.fromEntries(Object.keys(BLANK).map((k) => [k, ARR.includes(k) ? arrToList(inst[k]) : inst[k] ?? ''])) : { ...BLANK, contact_name: profile?.full_name || '', phone: profile?.phone || '', email: profile?.email || '' }
  const [f, setF] = useState(init)
  const [busy, setBusy] = useState(false)
  const [up, setUp] = useState(false)
  const set = (k) => (e) => setF({ ...f, [k]: e.target.value })

  async function cover(e) {
    const file = e.target.files?.[0]; if (!file) return
    setUp(true)
    try {
      const path = await uploadFile('media', user.id, file)
      setF({ ...f, cover_image: supabase.storage.from('media').getPublicUrl(path).data.publicUrl })
    } catch (err) { toast(errMsg(err), 'err') }
    setUp(false)
  }

  async function save(e) {
    e.preventDefault(); setBusy(true)
    const row = { ...f }
    for (const k of ARR) row[k] = listToArr(row[k])
    for (const k of NUM) row[k] = row[k] === '' || row[k] == null ? null : Number(row[k])
    for (const k of Object.keys(row)) if (row[k] === '' && !ARR.includes(k)) row[k] = k === 'area' ? '' : null
    let res
    if (inst) res = await supabase.from('institutes').update(row).eq('id', inst.id).select().single()
    else res = await supabase.from('institutes').insert({ ...row, slug: `${slugify(f.name)}-${slugify(f.area) || 'patna'}-${Math.random().toString(36).slice(2, 6)}` }).select().single()
    setBusy(false)
    if (res.error) return toast(errMsg(res.error), 'err')
    toast(inst ? 'Listing updated' + (inst.status === 'rejected' ? ' and re-submitted for review' : '') : 'Listing submitted! Nextute will review and approve it shortly.')
    onSaved(res.data)
  }

  return (
    <form className="card pad-l" onSubmit={save}>
      <div className="form-sec"><h3>Basic details</h3>
        <div className="form-grid">
          <Field label="Institute name"><input required value={f.name} onChange={set('name')} /></Field>
          <Field label="Tagline"><input value={f.tagline} onChange={set('tagline')} placeholder="e.g. Best NEET coaching in Kankarbagh" /></Field>
          <Field label="About the institute" full><textarea rows={4} value={f.description} onChange={set('description')} /></Field>
          <Field label="Cover photo" full>
            <div className="row-ic gap wrap">
              {f.cover_image && <img src={f.cover_image} alt="" className="cover-prev" />}
              <label className="btn outline sm"><Icon name="plus" size={16} /> {up ? 'Uploading…' : f.cover_image ? 'Change photo' : 'Upload photo'}<input type="file" accept="image/*" hidden onChange={cover} /></label>
            </div>
          </Field>
        </div>
      </div>
      <div className="form-sec"><h3>Location & contact</h3>
        <div className="form-grid">
          <Field label="City"><input required value={f.city} onChange={set('city')} /></Field>
          <Field label="Area / locality"><input required value={f.area} onChange={set('area')} placeholder="e.g. Boring Road" /></Field>
          <Field label="Full address" full><input value={f.address} onChange={set('address')} /></Field>
          <Field label="Pincode"><input value={f.pincode} onChange={set('pincode')} inputMode="numeric" /></Field>
          <Field label="Google Maps link"><input value={f.map_url} onChange={set('map_url')} /></Field>
          <Field label="Contact person"><input value={f.contact_name} onChange={set('contact_name')} /></Field>
          <Field label="Phone"><input value={f.phone} onChange={set('phone')} /></Field>
          <Field label="WhatsApp"><input value={f.whatsapp} onChange={set('whatsapp')} /></Field>
          <Field label="Email"><input type="email" value={f.email} onChange={set('email')} /></Field>
          <Field label="Website"><input value={f.website} onChange={set('website')} /></Field>
          <Field label="Established (year)"><input value={f.established_year} onChange={set('established_year')} inputMode="numeric" /></Field>
        </div>
      </div>
      <div className="form-sec"><h3>Courses & fees</h3>
        <div className="form-grid">
          <Field label="Exams" hint="Comma separated, e.g. JEE, NEET, Boards"><input value={f.exams} onChange={set('exams')} /></Field>
          <Field label="Classes" hint="e.g. 9, 10, 11, 12, Dropper"><input value={f.classes} onChange={set('classes')} /></Field>
          <Field label="Subjects" hint="e.g. Physics, Chemistry, Maths, Biology"><input value={f.subjects} onChange={set('subjects')} /></Field>
          <Field label="Boards" hint="e.g. CBSE, BSEB"><input value={f.boards} onChange={set('boards')} /></Field>
          <Field label="Mode"><select value={f.mode} onChange={set('mode')}><option>Offline</option><option>Online</option><option>Hybrid</option></select></Field>
          <Field label="For"><select value={f.gender || 'Co-ed'} onChange={set('gender')}><option>Co-ed</option><option>Boys</option><option>Girls</option></select></Field>
          <Field label="Fee from (₹)"><input value={f.fee_min} onChange={set('fee_min')} inputMode="numeric" /></Field>
          <Field label="Fee up to (₹)"><input value={f.fee_max} onChange={set('fee_max')} inputMode="numeric" /></Field>
          <Field label="Fee note" full><input value={f.fee_note} onChange={set('fee_note')} placeholder="e.g. per year, installments available" /></Field>
          <Field label="Batch size"><input value={f.batch_size} onChange={set('batch_size')} inputMode="numeric" /></Field>
          <Field label="Timings"><input value={f.timings} onChange={set('timings')} placeholder="7 AM – 8 PM" /></Field>
          <Field label="Scholarship"><input value={f.scholarship} onChange={set('scholarship')} /></Field>
          <Field label="Facilities" hint="e.g. AC classrooms, Library, Doubt counter"><input value={f.facilities} onChange={set('facilities')} /></Field>
        </div>
      </div>
      <button className="btn lg" disabled={busy || up}>{busy ? 'Saving…' : inst ? 'Save changes' : 'Submit listing for review'}</button>
    </form>
  )
}
