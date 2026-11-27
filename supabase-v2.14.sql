-- Prompt Battle V2.14 : une seule note par équipe et par manche, de 1 à 5 étoiles, par demi-étoile.
-- À lancer dans le SQL Editor de Supabase, AVANT de mettre la V2.14.0 en ligne.
--
-- Additif : compatible avec la V2.13.0 en ligne. Les anciennes notes (4 critères) restent lisibles :
-- leur note en étoiles se calcule avec total / 4. Aucune règle de sécurité n'est modifiée.
-- La V2.14.0 ne remplit plus les 4 critères : ils deviennent facultatifs.

-- 1. La note unique, par demi-étoile (1 ; 1,5 ; 2 ; ... ; 5).
alter table public.trainer_evaluations
  add column if not exists stars numeric(2,1);

do $$
begin
  if not exists (select 1 from pg_constraint where conname = 'trainer_evaluations_stars_check') then
    alter table public.trainer_evaluations
      add constraint trainer_evaluations_stars_check
      check (stars is null or (stars >= 1 and stars <= 5 and stars * 2 = trunc(stars * 2)));
  end if;
end $$;

-- 2. Les 4 critères deviennent facultatifs (la V2.14.0 ne les remplit plus).
alter table public.trainer_evaluations
  alter column pertinence drop not null,
  alter column precision drop not null,
  alter column context_score drop not null,
  alter column utility drop not null;

-- 3. Classement en étoiles : même règles d'accès que get_ranking_totals (V2.13b).
--    Pour une ancienne note à 4 critères, on renvoie total / 4.
create or replace function public.get_ranking_stars(p_session_id uuid)
returns table (team_id uuid, round_number integer, stars numeric)
language sql
stable
security definer
set search_path = public
as $$
  select e.team_id, e.round_number, coalesce(e.stars, e.total / 4.0)
  from public.trainer_evaluations e
  join public.sessions s on s.id = e.session_id
  where e.session_id = p_session_id
    and (
      s.created_by = auth.uid()
      or (
        s.ranking_published = true
        and exists (select 1 from public.teams t
                    where t.session_id = s.id and t.owner_user_id = auth.uid())
      )
    );
$$;

revoke all on function public.get_ranking_stars(uuid) from public, anon;
grant execute on function public.get_ranking_stars(uuid) to authenticated;

-- Pour revenir en arrière (sans effet sur la V2.13.0) : drop function public.get_ranking_stars(uuid);
-- La colonne stars et les critères facultatifs peuvent rester.
