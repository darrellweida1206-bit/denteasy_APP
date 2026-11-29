// Runner supplies a brand-new PostgreSQL cluster and two independent connections.
// The fixture refuses to run in an initialized Supabase database.
const assert=require('node:assert/strict');
const {readFileSync,readdirSync}=require('node:fs');
const {join}=require('node:path');
const {randomUUID}=require('node:crypto');
module.exports=async function verify(Client,config,dir){
  const a=new Client(config),b=new Client(config),clinic=new Client(config);
  const patients=[randomUUID(),randomUUID()],admin=randomUUID();
  await Promise.all([a.connect(),b.connect(),clinic.connect()]);
  const one=async(c,q,args=[])=>(await c.query(q,args)).rows[0];
  const scalar=async(c,q,args=[])=>Object.values(await one(c,q,args))[0];
  const login=async(c,id)=>{await c.query('reset role;set role authenticated');await c.query("select set_config('request.jwt.claim.sub',$1,false)",[id]);};
  try{
    assert.equal(await scalar(clinic,"select to_regnamespace('auth') is null"),true);
    await clinic.query(`create role anon;create role authenticated;create role service_role;
      create schema auth;create schema extensions;
      create table auth.users(id uuid primary key,email text,email_confirmed_at timestamptz,raw_user_meta_data jsonb,raw_app_meta_data jsonb default '{"provider":"google"}');
      create function auth.uid() returns uuid language sql stable as $$select nullif(current_setting('request.jwt.claim.sub',true),'')::uuid$$;
      grant usage on schema auth to authenticated;`);
    for(const name of ['schema.sql','seed.sql','upgrade_admin.sql','upgrade_schedule_display.sql','upgrade_reservation_no_show.sql',...readdirSync(join(dir,'migrations')).filter(n=>n.endsWith('_visit_changes.sql')).map(n=>'migrations/'+n)]){
      await clinic.query(readFileSync(join(dir,name),'utf8'));
    }
    for(const id of [...patients,admin])await clinic.query("insert into auth.users values($1,'demo@example.invalid',now(),'{\"full_name\":\"Demo\"}')",[id]);
    await clinic.query('insert into public.clinic_admins values($1)',[admin]);
    await Promise.all([login(a,patients[0]),login(b,patients[1])]);
    const svc=await one(a,'select * from public.services order by id limit 1');
    const doc=await scalar(a,'select min(id) from public.doctors');
    const slot=async(c,offset)=> (await c.query("select * from public.get_available_slots($1,(now() at time zone 'Asia/Jakarta')::date+$2::int,$3)",[doc,offset,svc.duration_minutes])).rows;
    let slots=[],day=1;
    for(;day<8;day++){slots=await slot(a,day);if(slots.length>=7)break;}
    assert.ok(slots.length>=7);
    const book=(c,start)=>one(c,`select * from public.create_reservation($1,$2,$3,'QRIS',$4,$5,false,$6)`,
      [randomUUID(),doc,start,svc.price,svc.duration_minutes,JSON.stringify([{service_id:Number(svc.id),addon_ids:[]}])]);
    await assert.rejects(book(a,slots[0].start_at),/nomor telepon/i);
    for(const [i,c] of [a,b].entries())await c.query("update public.profiles set phone='081234567890' where id=$1",[patients[i]]);
    const old=await book(a,slots[0].start_at);
    const choices=await a.query('select * from public.replacement_slots($1)',[old.id]);
    assert.ok(choices.rows.length>0 && choices.rows.length<=3);
    const move=(c,req,start,version=0)=>scalar(c,'select public.move_visit($1,$2,$3,$4,$5,null)',[old.id,version,req,doc,start]);
    await assert.rejects(move(b,randomUUID(),slots[5].start_at),/tidak tersedia/);
    // Hold an actual checkout transaction and confirm the second writer waits on a DB lock.
    async function race(holder,waiter,work,verifyFailure){
      const pid=await scalar(waiter,'select pg_backend_pid()');
      let finished=false;
      const outcome=work().then(value=>({value}),error=>({error})).finally(()=>finished=true);
      let waiting=false;
      for(let i=0;i<80&&!finished;i++){
        waiting=await scalar(clinic,"select wait_event_type='Lock' from pg_stat_activity where pid=$1",[pid]);
        if(waiting)break;
        await new Promise(r=>setTimeout(r,25));
      }
      await holder.query('commit');
      const result=await outcome;
      assert.equal(waiting,true,'Second transaction should have been waiting on a real PostgreSQL lock');
      if(typeof verifyFailure==='function'){
        assert.equal(result.error,undefined);
        verifyFailure(result.value);
      }else{
        assert.match(result.error?.message||'',verifyFailure);
      }
    }
    await b.query('begin');const busy=await book(b,slots[6].start_at);
    await race(b,a,()=>move(a,randomUUID(),slots[6].start_at),/terisi|tersedia/);
    assert.equal(+new Date(await scalar(a,'select start_at from public.reservations where id=$1',[old.id])),+old.start_at);
    const request=randomUUID();
    assert.equal(await move(a,request,slots[2].start_at),old.id);
    assert.equal(await move(a,request,slots[2].start_at),old.id);
    const updated=await one(a,'select * from public.reservations where id=$1',[old.id]);
    for(const key of ['id','booking_code','total_price','deposit_amount'])assert.equal(updated[key],old[key]);
    assert.equal((await a.query('select * from public.visit_notifications')).rowCount,1);
    assert.equal((await b.query('select * from public.visit_notifications')).rowCount,0);
    await assert.rejects(a.query('select public.cancel_visit_version($1,0)',[old.id]),/berubah/);
    await assert.rejects(a.query('select public.closure_preview($1,$2,$3)',[doc,updated.start_at,updated.end_at]),/administrator/);
    await login(clinic,admin);
    const t1=new Date(+updated.start_at+60000),t2=new Date(+updated.start_at+600000);
    const preview=await scalar(clinic,'select public.closure_preview($1,$2,$3)',[doc,t1,t2]);
    assert.equal(preview[0].id,old.id);
    const close=(start,end,preview)=>scalar(clinic,'select public.close_doctor_interval($1,$2,$3,$4,$5,$6)',[randomUUID(),doc,start,end,'Dokter berhalangan',JSON.stringify(preview)]);
    await assert.rejects(close(t1,t2,[]),/pratinjau/);
    await close(t1,t2,preview);
    assert.equal(await scalar(a,'select status from public.reservations where id=$1',[old.id]),'cancelled');
    assert.equal((await a.query('select * from public.visit_notifications')).rowCount,2);
    const notice=await scalar(a,"select id from public.visit_notifications where kind='cancel'");
    await b.query('select public.read_visit_notice($1)',[notice]);
    assert.equal(await scalar(a,'select read_at from public.visit_notifications where id=$1',[notice]),null);
    await a.query('select public.read_visit_notice($1)',[notice]);
    assert.ok(await scalar(a,'select read_at from public.visit_notifications where id=$1',[notice]));
    await clinic.query('reset role');
    // Closure first holds doctor lock. Checkout must re-read availability when it acquires its shared lock.
    let day2=day+1, next=[];
    while(next.length<3 && day2<15){next=await slot(a,day2++);}
    const t=next[0];await login(clinic,admin);await clinic.query('begin');
    await close(t.start_at,t.end_at,[]);
    // Inspect lock state using a separate superuser since clinic is the lock holder.
    await b.query('reset role');
    const wait=a.query('select pg_backend_pid()'); const pid=(await wait).rows[0].pg_backend_pid;
    const competing=book(a,t.start_at).then(()=>null,e=>e);
    let blocked=false;
    for(let i=0;i<80;i++){blocked=await scalar(b,"select wait_event_type='Lock' from pg_stat_activity where pid=$1",[pid]);if(blocked)break;await new Promise(r=>setTimeout(r,25));}
    assert.ok(blocked);await clinic.query('commit');assert.match((await competing).message,/tersedia/);
    await clinic.query('reset role');await login(b,patients[1]);
    const clear=(await slot(a,day)).find(x=>+x.start_at>=+busy.end_at);
    assert.ok(clear); if(clear){await b.query('begin');await book(b,clear.start_at);await race(b,a,()=>book(a,clear.start_at),/terisi|tersedia/);}
    // Worker lease, stale reminders, token transfer and rejection of stale legacy cancellations.
    const token='demo-device-token-1234567890123456';
    await a.query('select public.visit_reminders(true), public.visit_device($1,true)',[token]);
    let c=await clinic.query("insert into public.reservations(user_id,request_id,doctor_id,doctor_name,start_at,end_at,total_price,created_at) values($1,$2,$3,'Demo',now()+interval '23 hours 56 min',now()+interval '24 hours 16 min',5000,now()-interval '3 days') returning id",[patients[0],randomUUID(),await scalar(clinic,'select max(id) from public.doctors')]);
    const reminderId=c.rows[0].id;
    await clinic.query('select public.prepare_visit_reminders();select public.prepare_visit_reminders()');
    assert.equal(Number(await scalar(clinic,"select count(*) from public.visit_notifications where reservation_id=$1 and kind='reminder'",[reminderId])),1);
    let job=await scalar(clinic,'select public.claim_visit_delivery(true,false)');
    assert.equal(job.destination,token);
    assert.equal(await scalar(clinic,'select public.claim_visit_delivery(true,false)'),null);
    await clinic.query("select public.finish_visit_delivery($1,$2,'retry')",[job.id,job.claim]);
    assert.equal(await scalar(clinic,"select state from denteasy_private.deliveries where id=$1",[job.id]),'ready');
    await clinic.query("update denteasy_private.deliveries set run_at=now() where id=$1",[job.id]);
    await b.query('select public.visit_device($1,true)',[token]);
    assert.ok((await scalar(clinic,'select public.claim_visit_delivery(true,false)')).skip);
    await a.query('select public.visit_reminders(false)');
    // Consume other queued demo cancellation emails until reaching the stale reminder.
    let skipped=false;
    for(let i=0;i<8;i++){
      const j=await scalar(clinic,'select public.claim_visit_delivery(false,true)');
      if(!j)break;if(j.skip){skipped=true;continue;}
      await clinic.query("select public.finish_visit_delivery($1,$2,'sent')",[j.id,j.claim]);
    }
    assert.ok(skipped);
    await assert.rejects(a.query('select public.cancel_reservation($1)',[old.id]),/terbaru/);
    await assert.rejects(a.query('insert into public.visit_notifications(kind) values(\'move\')'),/permission denied/);
    const otherDoc=await scalar(clinic,'select max(id) from public.doctors');
    const dateS=await scalar(clinic,"select ($1::timestamptz at time zone 'Asia/Jakarta')::date::text",[t.start_at]);
    const otherSlots=await a.query('select * from public.get_available_slots($1,$2,$3)',[otherDoc,dateS,svc.duration_minutes]);
    assert.ok(otherSlots.rows.some(x=>+x.start_at===+t.start_at));
    assert.ok(otherSlots.rows.every(x=>{const h=new Date(+x.start_at+7*3600000).getUTCHours(), end=new Date(+x.end_at+7*3600000);return h>=13||end.getUTCHours()<12||end.getUTCHours()===12&&end.getUTCMinutes()===0;}));
    // Admin can rescue a near-term booking, then mark an ended visit absent.
    const shortId=await scalar(clinic,"insert into public.reservations(user_id,request_id,doctor_id,doctor_name,start_at,end_at,total_price) values($1,$2,$3,'Demo',now()+interval '45 min',now()+interval '75 min',0) returning id",[patients[0],randomUUID(),otherDoc]);
    await assert.rejects(a.query('select public.cancel_visit_version($1,0)',[shortId]),/dibatalkan/);
    await assert.rejects(a.query('select public.move_visit($1,0,$2,$3,$4,null)',[shortId,randomUUID(),otherDoc,t.start_at]),/Waktu/);
    await login(clinic,admin);
    await assert.rejects(clinic.query("select public.cancel_visit_version($1,0,'')",[shortId]),/alasan/);
    await clinic.query("select public.cancel_visit_version($1,0,'Permintaan pasien')",[shortId]);
    await clinic.query('reset role');
    const active=await scalar(clinic,"insert into public.reservations(user_id,request_id,doctor_id,doctor_name,start_at,end_at,total_price) values($1,$2,$3,'Demo',now()-interval '10 min',now()+interval '10 min',0) returning id",[patients[0],randomUUID(),otherDoc]);
    await login(clinic,admin);
    const end=new Date(Date.now()+5*60000),start=new Date(Date.now()-60000);
    // Keep this one-day closure valid on both sides of midnight WIB.
    if(new Date(+end+7*3600000).getUTCDate()===new Date(+start+7*3600000).getUTCDate()){
      const partial=await scalar(clinic,'select public.closure_preview($1,$2,$3)',[otherDoc,start,end]);
      assert.ok(partial.find(x=>x.id===active)?.ongoing);
      await clinic.query('select public.close_doctor_interval($1,$2,$3,$4,$5,$6)',[randomUUID(),otherDoc,start,end,'Interupsi',JSON.stringify(partial)]);
      assert.equal(await scalar(clinic,'select status from public.reservations where id=$1',[active]),'confirmed');
    }
    await assert.rejects(clinic.query("select public.admin_reservation($1,'complete')",[active]),/Status atau waktu/);
    await clinic.query('reset role');
    await clinic.query("update public.reservations set start_at=now()-interval '2 hours',end_at=now()-interval '1 hour' where id=$1",[active]);
    await login(clinic,admin);
    await clinic.query("select public.admin_reservation($1,'no_show')",[active]);
    assert.equal(await scalar(clinic,'select status from public.reservations where id=$1',[active]),'no_show');
    await clinic.query('reset role');
    await clinic.query('set role anon');
    await assert.rejects(clinic.query('select * from public.visit_notifications'),/permission denied/);
    await assert.rejects(clinic.query('select public.prepare_visit_reminders()'),/permission denied/);
    await clinic.query('reset role');
    const consentMigration=readdirSync(join(dir,'migrations')).find(n=>n.endsWith('_visit_proposal_consent.sql'));
    assert.ok(consentMigration);
    await clinic.query(readFileSync(join(dir,'migrations',consentMigration),'utf8'));
    const inboxMigration=readdirSync(join(dir,'migrations')).find(n=>n.endsWith('_visit_schedule_inbox.sql'));
    assert.ok(inboxMigration);
    await clinic.query(readFileSync(join(dir,'migrations',inboxMigration),'utf8'));
    const optionalReasonMigration=readdirSync(join(dir,'migrations')).find(n=>n.endsWith('_optional_visit_proposal_reason.sql'));
    assert.ok(optionalReasonMigration);
    await clinic.query(readFileSync(join(dir,'migrations',optionalReasonMigration),'utf8'));
    let consentSlots=[];
    for(let offset=14;offset<=20;offset++){
      consentSlots=await slot(a,offset);
      if(consentSlots.length>10)break;
    }
    assert.ok(consentSlots.length>10);
    const [from,declinedTo,expiredTo,racedTo,acceptedTo]=[0,2,4,6,10].map(i=>consentSlots[i]);
    const original=await book(a,from.start_at);
    const propose=(c,request,time,version=0,reason='Permintaan penyesuaian praktik')=>scalar(c,'select public.propose_visit_move($1,$2,$3,$4,$5,$6)',
      [original.id,version,request,doc,time,reason]);
    const respond=(c,id,accept)=>scalar(c,'select public.respond_visit_proposal($1,$2)',[id,accept]);
    const latest=c=>scalar(c,'select public.latest_visit_proposal($1)',[original.id]);
    const dayString=await scalar(clinic,"select ($1::timestamptz at time zone 'Asia/Jakarta')::date::text",[from.start_at]);
    const dayList=c=>scalar(c,'select public.visit_change_day($1,$2)',[original.id,dayString]);
    const snapshot=async()=>one(a,'select * from public.reservations where id=$1',[original.id]);
    const sameSchedule=async()=>assert.equal(+(await snapshot()).start_at,+original.start_at);

    await assert.rejects(propose(a,randomUUID(),declinedTo.start_at),/administrator/);
    await assert.rejects(dayList(b),/tidak tersedia/);
    await login(clinic,admin);
    await assert.rejects(move(clinic,randomUUID(),declinedTo.start_at),/Ajukan perubahan/);
    await assert.rejects(propose(clinic,randomUUID(),declinedTo.start_at,0,'x'.repeat(501)),/maksimal 500/);
    const denied=await propose(clinic,randomUUID(),declinedTo.start_at,0,null);
    assert.equal(await propose(clinic,denied,declinedTo.start_at,0,'  '),denied);
    assert.equal((await latest(a)).reason,null);
    assert.equal((await latest(a)).status,'pending');
    assert.equal(await latest(b),null);
    await assert.rejects(respond(b,denied,true),/tidak tersedia/);
    await assert.rejects(respond(clinic,denied,true),/tidak tersedia/);
    await sameSchedule();
    assert.equal(Number(await scalar(a,"select count(*) from public.visit_notifications where event_key=$1",['proposal/'+denied])),1);
    assert.equal(await respond(a,denied,false),'declined');
    assert.equal(await respond(a,denied,true),'declined');
    assert.equal((await latest(clinic)).status,'declined');
    await sameSchedule();

    const expired=await propose(clinic,randomUUID(),expiredTo.start_at);
    await clinic.query('reset role');
    await clinic.query("update denteasy_private.visit_proposals set expires_at=now()-interval '1 second' where id=$1",[expired]);
    assert.equal((await latest(a)).status,'expired');
    assert.equal(await respond(a,expired,true),'expired');
    await sameSchedule();
    await login(clinic,admin);
    const superseded=await propose(clinic,randomUUID(),declinedTo.start_at);
    const contested=await propose(clinic,randomUUID(),racedTo.start_at);
    assert.equal(await respond(a,superseded,true),'superseded');
    await clinic.query('reset role');
    const dayBefore=await dayList(a);
    const inspect=(day,time)=>day.slots.find(s=>String(s.doctor_id)===String(doc)&&+new Date(s.start_at)===+time)?.status;
    assert.equal(inspect(dayBefore,from.start_at),'current');
    assert.equal(inspect(dayBefore,racedTo.start_at),'available'); // Proposal does not reserve the destination.

    await b.query('begin');
    await book(b,racedTo.start_at);
    await race(b,a,()=>respond(a,contested,true),result=>assert.equal(result,'unavailable'));
    assert.equal((await latest(a)).status,'unavailable');
    await sameSchedule();
    assert.equal(inspect(await dayList(a),racedTo.start_at),'unavailable');

    await login(clinic,admin);
    const accepted=await propose(clinic,randomUUID(),acceptedTo.start_at);
    assert.equal(await respond(a,accepted,true),'accepted');
    assert.equal(await respond(a,accepted,true),'accepted');
    assert.equal((await latest(clinic)).status,'accepted');
    const moved=await snapshot();
    assert.equal(+moved.start_at,+acceptedTo.start_at);
    for(const key of ['id','booking_code','total_price','deposit_amount'])assert.equal(moved[key],original[key]);
    assert.equal(Number(await scalar(a,"select count(*) from public.visit_notifications where event_key=$1",['move/'+accepted])),1);
    const history=c=>scalar(c,'select public.latest_visit_move($1)',[original.id]);
    assert.equal(+(new Date((await history(a)).new_start)),+moved.start_at);
    assert.equal(+(new Date((await history(clinic)).old_start)),+original.start_at);
    assert.equal(await history(b),null);
    const outstanding=await propose(clinic,randomUUID(),declinedTo.start_at,1);
    await a.query('select public.cancel_visit_version($1,1)',[original.id]);
    assert.equal(await respond(a,outstanding,true),'superseded');
    await clinic.query('reset role');
    await clinic.query('set role anon');
    await assert.rejects(latest(clinic),/permission denied/);
    await assert.rejects(history(clinic),/permission denied/);
    await login(clinic,admin);
    const log=(c,id)=>c.query('select * from public.visit_notifications where reservation_id=$1 order by event_key',[id]).then(r=>r.rows);
    const patientLog=await log(a,original.id),adminLog=await log(clinic,original.id);
    assert.deepEqual(await log(b,original.id),[]);
    assert.equal(adminLog.length,patientLog.length);
    for(const p of patientLog){
      const copies=adminLog.filter(x=>x.event_key===p.event_key+'/admin/'+admin);
      assert.equal(copies.length,1);
      assert.equal(copies[0].user_id,admin);
      assert.equal(!!p.read_at,p.actor_id===patients[0]);
      assert.equal(!!copies[0].read_at,copies[0].actor_id===admin);
    }
    for(const key of ['booking/'+original.id,'decision/'+denied,'decision/'+contested,'move/'+accepted,'cancel/'+original.id]){
      assert.ok(patientLog.some(n=>n.event_key===key));
    }
    assert.match(patientLog.find(n=>n.kind==='move').message,/disetujui.*dari.*ke/i);
    const incoming=adminLog.find(n=>n.kind==='cancel');
    await b.query('select public.read_visit_notice($1)',[incoming.id]);
    assert.equal((await log(clinic,original.id)).find(n=>n.id===incoming.id).read_at,null);
    await clinic.query('select public.read_visit_notice($1)',[incoming.id]);
    assert.ok((await log(clinic,original.id)).find(n=>n.id===incoming.id).read_at);
    const demo=await book(a,original.start_at);
    const moveId=randomUUID();
    for(let i=0;i<2;i++) await a.query('select public.move_visit($1,0,$2,$3,$4,null)',[demo.id,moveId,doc,acceptedTo.start_at]);
    assert.equal((await log(clinic,demo.id)).filter(n=>n.kind==='move').length,1);
    await clinic.query("select public.cancel_visit_version($1,1,'Dokter berhalangan')",[demo.id]);
    assert.match((await log(a,demo.id)).find(n=>n.kind==='cancel').message,/Dokter berhalangan/);
    const closureDemo=await book(a,original.start_at);
    const cpreview=await scalar(clinic,'select public.closure_preview($1,$2,$3)',[doc,original.start_at,original.end_at]);
    await close(original.start_at,original.end_at,cpreview);
    assert.match((await log(a,closureDemo.id)).find(n=>n.kind==='cancel').message,/Dokter berhalangan/);
    assert.equal((await log(clinic,closureDemo.id)).filter(n=>n.kind==='cancel').length,1);
    await clinic.query('reset role');

    // Apply the limit after old moves exist to verify the migration backfill.
    await clinic.query('reset role');
    const limitMigration=readdirSync(join(dir,'migrations')).find(n=>n.endsWith('_limit_patient_reschedule.sql'));
    assert.ok(limitMigration);
    await clinic.query(readFileSync(join(dir,'migrations',limitMigration),'utf8'));
    const used=id=>scalar(a,'select patient_reschedule_used from public.reservations where id=$1',[id]);
    assert.equal(await used(demo.id),true);
    assert.equal(await used(original.id),false);

    const limited=await book(a,acceptedTo.start_at);
    let otherDaySlots=[];
    for(let offset=21;offset<=28;offset++){
      otherDaySlots=await slot(a,offset);
      if(otherDaySlots.length>=5)break;
    }
    assert.ok(otherDaySlots.length>=5);
    const firstMoveTo=otherDaySlots[0].start_at;
    const clinicMoveTo=otherDaySlots[4].start_at;
    const selfMove=(version,request,time)=>scalar(a,'select public.move_visit($1,$2,$3,$4,$5,null)',
      [limited.id,version,request,doc,time]);
    await assert.rejects(selfMove(0,randomUUID(),racedTo.start_at),/tidak tersedia/);
    assert.equal(await used(limited.id),false);
    const selfRequest=randomUUID();
    assert.equal(await selfMove(0,selfRequest,firstMoveTo),limited.id);
    assert.equal(await selfMove(0,selfRequest,firstMoveTo),limited.id);
    assert.equal(await used(limited.id),true);
    await assert.rejects(selfMove(1,randomUUID(),clinicMoveTo),/Jatah ubah jadwal mandiri/);
    await login(clinic,admin);
    const afterLimit=await scalar(clinic,'select public.propose_visit_move($1,1,$2,$3,$4,null)',
      [limited.id,randomUUID(),doc,clinicMoveTo]);
    assert.equal(await respond(a,afterLimit,true),'accepted');
    assert.equal(await used(limited.id),true);
    await assert.rejects(selfMove(2,randomUUID(),acceptedTo.start_at),/Jatah ubah jadwal mandiri/);
    await a.query('select public.cancel_visit_version($1,2)',[limited.id]);
    assert.equal(await scalar(a,'select status from public.reservations where id=$1',[limited.id]),'cancelled');
    console.log('PASS: historical moves, one successful self-service move, retries, slot conflicts, clinic consent and cancellation.');

    // Push admin: antrean yang sama, hanya untuk tindakan pasien dan perangkat admin.
    await clinic.query('reset role');
    for(const suffix of ['_dispatch_visit_push_immediately.sql','_admin_visit_push.sql']){
      const name=readdirSync(join(dir,'migrations')).find(n=>n.endsWith(suffix));
      assert.ok(name);
      await clinic.query(readFileSync(join(dir,'migrations',name),'utf8'));
    }
    const adminToken='demo-admin-token-1234567890123456',patientToken='demo-patient-token-123456789012';
    await login(clinic,admin);
    await clinic.query('select public.visit_device($1,true)',[adminToken]);
    await a.query('select public.visit_device($1,true)',[patientToken]);
    await clinic.query('reset role');
    await clinic.query('delete from denteasy_private.deliveries');
    // Baca antrean sebagai superuser lewat koneksi b, lalu kembalikan perannya.
    const queued=async()=>{
      await clinic.query('reset role');
      const rows=(await clinic.query(`select n.kind,n.for_admin,n.user_id,d.destination,d.channel
        from denteasy_private.deliveries d join public.visit_notifications n on n.id=d.notice_id order by d.id`)).rows;
      await clinic.query('delete from denteasy_private.deliveries');
      return rows;
    };
    const toAdmin=rows=>rows.filter(r=>r.for_admin);
    const expectAdmin=(rows,kind)=>{
      assert.equal(toAdmin(rows).length,1,'satu push admin untuk '+kind);
      const [r]=toAdmin(rows);
      assert.deepEqual([r.kind,r.user_id,r.destination,r.channel],[kind,admin,adminToken,'push']);
      assert.ok(rows.filter(x=>!x.for_admin).every(x=>x.destination!==adminToken));
    };
    let pushSlots=[];
    for(let offset=2;offset<=13;offset++){
      pushSlots=await slot(a,offset);
      if(pushSlots.length>=9)break;
    }
    assert.ok(pushSlots.length>=9);
    const pushVisit=await book(a,pushSlots[0].start_at);
    let rows=await queued();
    expectAdmin(rows,'booking');
    assert.equal(rows.length,1); // Booking sendiri tidak mengirim apa pun ke pasien.
    await a.query('select public.move_visit($1,0,$2,$3,$4,null)',[pushVisit.id,randomUUID(),doc,pushSlots[2].start_at]);
    rows=await queued();
    expectAdmin(rows,'move');
    assert.equal(rows.length,1);
    const offer=async(version,time)=>{
      await login(clinic,admin);
      return scalar(clinic,'select public.propose_visit_move($1,$2,$3,$4,$5,null)',[pushVisit.id,version,randomUUID(),doc,time]);
    };
    const refused=await offer(1,pushSlots[4].start_at);
    rows=await queued(); // Usulan klinik hanya untuk pasien.
    assert.deepEqual(rows.map(r=>[r.kind,r.for_admin,r.destination]),[['proposal',false,patientToken]]);
    await respond(a,refused,false);
    rows=await queued();
    expectAdmin(rows,'decision');
    assert.equal(rows.length,1);
    const approved=await offer(1,pushSlots[6].start_at);
    await queued();
    await respond(a,approved,true);
    rows=await queued();
    expectAdmin(rows,'move');
    assert.equal(rows.length,1);
    await a.query('select public.cancel_visit_version($1,2)',[pushVisit.id]);
    rows=await queued();
    expectAdmin(rows,'cancel');
    assert.equal(rows.length,1); // Tidak ada email untuk admin.
    // Pembatalan oleh klinik tetap push dan email pasien, tanpa push ke admin.
    const byClinic=await book(a,pushSlots[8].start_at);
    await queued();
    await login(clinic,admin);
    await clinic.query("select public.cancel_visit_version($1,0,'Dokter berhalangan')",[byClinic.id]);
    rows=await queued();
    assert.equal(toAdmin(rows).length,0);
    assert.deepEqual(rows.map(r=>r.channel).sort(),['email','push']);
    assert.equal(rows.find(r=>r.channel==='push').destination,patientToken);

    // Pergantian akun dan pencabutan hak membatalkan kiriman yang sudah antre.
    const claim=()=>scalar(clinic,'select public.claim_visit_delivery(true,false)');
    const queueOne=async()=>{
      await clinic.query('reset role');
      await clinic.query('delete from denteasy_private.deliveries');
      await book(a,pushSlots[0].start_at).then(async v=>{
        await clinic.query('reset role');
        // Lepas slot tanpa membuat pemberitahuan tambahan.
        await clinic.query("update public.reservations set status='completed' where id=$1",[v.id]);
      });
    };
    await queueOne();
    let sent=await claim();
    assert.equal(sent.destination,adminToken);
    await clinic.query("select public.finish_visit_delivery($1,$2,'sent')",[sent.id,sent.claim]);
    await queueOne();
    await a.query('select public.visit_device($1,true)',[adminToken]); // Pasien masuk di HP admin.
    assert.ok((await claim()).skip);
    await login(clinic,admin);
    await clinic.query('select public.visit_device($1,true)',[adminToken]);
    await queueOne();
    await login(clinic,admin);
    await clinic.query('select public.visit_device($1,false)',[adminToken]); // Admin menonaktifkan.
    await clinic.query('reset role');
    assert.ok((await claim()).skip);
    await queueOne();
    assert.equal(await claim(),null);
    await login(clinic,admin);
    await clinic.query('select public.visit_device($1,true)',[adminToken]);
    await queueOne();
    await clinic.query('delete from public.clinic_admins where user_id=$1',[admin]);
    assert.ok((await claim()).skip);
    await queueOne();
    assert.equal(await claim(),null);
    await clinic.query('insert into public.clinic_admins values($1)',[admin]);
    await queueOne();
    sent=await claim();
    await clinic.query("select public.finish_visit_delivery($1,$2,'expired')",[sent.id,sent.claim]);
    assert.equal(Number(await scalar(clinic,'select count(*) from denteasy_private.devices where token=$1',[adminToken])),0);
    assert.equal(Number(await scalar(clinic,'select count(*) from denteasy_private.devices where token=$1',[patientToken])),1);
    console.log('PASS: admin push for patient booking, self move, approval, refusal and cancellation; none for clinic actions; no admin email; account switch, opt-out, revoked admin and expired token.');

    await clinic.query('reset role');
    await clinic.query('delete from public.clinic_admins where user_id=$1',[admin]);
    await login(clinic,admin);
    assert.deepEqual(await log(clinic,original.id),[]);
    console.log('PASS: two-way inbox for booking, cancellation, closure, move, proposal and decision, private history, per-user read state, retries and revoked admin access.');
    console.log('PASS: day grid, nonbinding proposal, patient-only decisions, approval with unchanged ID/deposit, refusal, expiry, supersession, overlapping checkout and one notification per request.');
    console.log('PASS: onboarding gate, persisted booking snapshots, duplicate move, stale version, inbox isolation, doctor closure, waiting concurrent transactions and role checks.');
  }finally{await Promise.all([a.end(),b.end(),clinic.end()]);}
};
