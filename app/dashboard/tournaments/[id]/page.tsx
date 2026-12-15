import {redirect,notFound} from 'next/navigation';
import {serverSupabase} from '@/lib/supabase/server';
import {CategoryManager} from '../../management';
import {CategoryPhase2,AdminAccessPanel} from '../../phase2-ui';
import {updateTournamentSettings} from '../../phase2-actions';
import Link from 'next/link';
import {ArrowLeft} from 'lucide-react';
import {headers} from 'next/headers';
export default async function ManageTournament({params,searchParams}:{params:Promise<{id:string}>;searchParams:Promise<{invite?:string}>}){
 const {id}=await params;const query=await searchParams;const s=await serverSupabase();const {data:{user}}=await s.auth.getUser();if(!user)redirect('/login');
 const {data:t}=await s.from('tournaments').select('*').eq('id',id).single();if(!t)notFound();
 const {data:membership}=t.organizer_id===user.id?{data:{role:'owner'}}:await s.from('tournament_admins').select('role').eq('tournament_id',id).eq('user_id',user.id).maybeSingle();if(!membership)notFound();
 const {data:cats}=await s.from('categories').select('*,entries(*,entry_members(*)),matches(*,entry_a:entries!matches_entry_a_id_fkey(display_name),entry_b:entries!matches_entry_b_id_fkey(display_name),match_games(*))').eq('tournament_id',id).order('created_at');
 const {data:admins}=await s.from('tournament_admins').select('user_id,role,profiles(display_name)').eq('tournament_id',id);
 const ownerProfile=await s.from('profiles').select('display_name').eq('id',t.organizer_id).maybeSingle();
 const adminRows=[{user_id:t.organizer_id,role:'owner',profiles:{display_name:ownerProfile.data?.display_name||'Tournament owner'}},...(admins||[])];
 const headerList=await headers();const host=headerList.get('x-forwarded-host')||headerList.get('host')||'localhost:3000';const proto=headerList.get('x-forwarded-proto')||'http';const inviteBaseUrl=process.env.NEXT_PUBLIC_SITE_URL||`${proto}://${host}`;
 const {data:invitations}=t.organizer_id===user.id?await s.from('tournament_admin_invitations').select('*').eq('tournament_id',id).is('accepted_at',null).order('created_at',{ascending:false}):{data:[]};
 return <div className="dashboard"><Link className="back-link" href="/dashboard"><ArrowLeft size={16}/> Dashboard</Link><div className="dash-head"><div><div className="eyebrow dark-eyebrow">TOURNAMENT MANAGER</div><h1>{t.title}</h1><p>{t.city} · {t.start_date} – {t.end_date}</p></div><span className={`status status-${t.status}`}>{t.status}</span></div>
 {membership.role!=='scorer'&&<CategoryManager tournamentId={id} categories={cats||[]}/>}
 {membership.role!=='scorer'&&<section className="manager-panel phase2-category"><div className="phase2-title"><div><h3>Tournament publishing & registration</h3><p>Open registration and publish the event for players and spectators.</p></div></div><form action={updateTournamentSettings} className="phase2-form"><input type="hidden" name="tournament_id" value={id}/><input type="hidden" name="slug" value={t.slug}/><label>Tournament status<select name="status" defaultValue={t.status}><option value="upcoming">Upcoming</option><option value="registration_open">Registration open</option><option value="live">Live</option><option value="completed">Completed</option></select></label><label>Visibility<select name="visibility" defaultValue={t.visibility}><option value="draft">Draft – private</option><option value="public">Public – listed on marketplace</option></select></label><label>Registration deadline<input type="date" name="registration_deadline" defaultValue={t.registration_deadline||''}/></label><label>Entry fee (INR)<input type="number" name="entry_fee" min="0" step="0.01" defaultValue={t.entry_fee||0}/></label><button className="btn btn-green">Save tournament settings</button></form></section>}
 {(cats||[]).map((category:any)=><section className="manager-panel phase2-category" key={`phase2-${category.id}`}><div className="manager-head"><div><div className="eyebrow dark-eyebrow">PHASE 2 TOOLS</div><h2>{category.name}</h2><p>Editing · CSV import · scoring{category.match_format==='round_robin'?' · standings':''}</p></div></div><CategoryPhase2 category={category} canManage={membership.role!=='scorer'}/></section>)}
 <AdminAccessPanel tournamentId={id} ownerId={t.organizer_id} userId={user.id} admins={adminRows} invitations={invitations||[]} inviteToken={query.invite} inviteBaseUrl={inviteBaseUrl}/>
 </div>;
}
