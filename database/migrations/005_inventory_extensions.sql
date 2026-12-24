-- Migración incremental y no destructiva para instalaciones donde 004 ya fue aplicada.
BEGIN;

ALTER TABLE public.finance_records
    ADD COLUMN IF NOT EXISTS updated_at TIMESTAMPTZ DEFAULT NOW();

CREATE INDEX IF NOT EXISTS finance_records_user_collection_idx
    ON public.finance_records(user_id, collection);

-- Las nuevas modalidades y escalas viven dentro de data JSONB para conservar
-- compatibilidad con lotes/ventas anteriores sin transformar registros reales.
UPDATE public.finance_records
SET updated_at = COALESCE(updated_at, NOW())
WHERE updated_at IS NULL;

COMMIT;
