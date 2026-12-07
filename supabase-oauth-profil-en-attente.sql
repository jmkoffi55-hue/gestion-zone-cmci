-- SUIVI DE ZONE CMCI — création sécurisée du profil après connexion Google / Facebook
-- NON EXÉCUTÉ. À relire avec le schéma réel (colonnes, déclencheurs sur auth.users, RLS)
-- avant toute exécution dans Supabase > SQL Editor.
--
-- Principe : un compte OAuth ne reçoit JAMAIS de droit élevé. Il est créé (ou complété)
-- avec role = 'member', status = 'pending', puis validé par un responsable autorisé.
-- La fonction ne touche pas un profil déjà approuvé, refusé ou doté d'un autre rôle.

create or replace function public.complete_oauth_profile(
  p_full_name text,
  p_assembly_id uuid,
  p_birth_date date default null,
  p_disciple_maker text default ''
)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  uid uuid := auth.uid();
  mail text;
  existing record;
begin
  if uid is null then
    raise exception 'Connexion requise';
  end if;
  if length(trim(coalesce(p_full_name, ''))) < 3 then
    raise exception 'Nom invalide';
  end if;
  if not exists (select 1 from public.assemblies where id = p_assembly_id) then
    raise exception 'Assemblée inconnue';
  end if;

  select email into mail from auth.users where id = uid;
  select * into existing from public.app_profiles where user_id = uid;

  if not found then
    insert into public.app_profiles
      (user_id, role, status, full_name, email, requested_assembly_id,
       birth_date, church_function, disciple_maker, disciple_maker_phone)
    values
      (uid, 'member', 'pending', trim(p_full_name), mail, p_assembly_id,
       p_birth_date, 'Aucune fonction', coalesce(p_disciple_maker, ''), '');
  elsif existing.status = 'pending' and existing.role = 'member'
        and existing.assembly_id is null then
    update public.app_profiles
       set full_name = trim(p_full_name),
           email = coalesce(email, mail),
           requested_assembly_id = p_assembly_id,
           birth_date = p_birth_date,
           disciple_maker = coalesce(p_disciple_maker, '')
     where user_id = uid;
  else
    raise exception 'Profil déjà existant';
  end if;
end;
$$;

revoke all on function public.complete_oauth_profile(text, uuid, date, text) from public, anon;
grant execute on function public.complete_oauth_profile(text, uuid, date, text) to authenticated;
