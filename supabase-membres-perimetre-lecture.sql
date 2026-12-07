-- SUIVI DE ZONE CMCI — correction du périmètre de lecture des membres
-- À exécuter dans Supabase > SQL Editor après les scripts v19 et v20.
-- Cette migration ne modifie aucun enregistrement ni aucun droit de saisie.
--
-- Problème corrigé :
-- Les membres approuvés reçoivent assembly_id lors de la validation de leur inscription,
-- mais l'ancienne fonction in_scope() ne reconnaissait que les administrateurs et dirigeants.
-- Ils ne pouvaient donc pas lire les données de leur propre assemblée.
--
-- Résultat attendu :
-- - membre approuvé : lecture dans sa seule assemblée ;
-- - membre en attente/refusé : aucun accès aux données métier ;
-- - dirigeant : périmètre hiérarchique et droits de saisie inchangés ;
-- - administrateur : accès inchangé ;
-- - les règles dédiées aux dons nominatifs et aux dîmes restent restrictives.

create or replace function public.in_scope(a uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select coalesce(
    exists (
      select 1
      from public.app_profiles p
      where p.user_id = auth.uid()
        and p.status = 'approved'
        and (
          p.role = 'admin'
          or (
            p.role = 'member'
            and p.status = 'approved'
            and p.assembly_id = a
          )
          or (
            p.role = 'leader'
            and (
              p.level = 'zone'
              or (p.level = 'assembly' and p.unit_id = a)
              or (
                p.level = 'sector'
                and p.unit_id = (
                  select sector_id from public.assemblies where id = a
                )
              )
              or (
                p.level = 'subcenter'
                and p.unit_id = (
                  select sub_center_id from public.assemblies where id = a
                )
              )
            )
          )
        )
    ),
    false
  );
$$;

-- Vérification non destructive : afficher les fonctions de périmètre en place.
select
  p.proname as function_name,
  pg_get_function_identity_arguments(p.oid) as arguments
from pg_proc p
join pg_namespace n on n.oid = p.pronamespace
where n.nspname = 'public'
  and p.proname in ('in_scope', 'can_edit', 'can_validate')
order by p.proname;
