-- Menambahkan role Manager dan Kitchen/Bar sesuai brief FIREFA.
-- Role lama (staff, super_admin) tetap tidak didukung; migrasi 006 sudah memastikan tidak ada data lama.
ALTER TABLE tenant_memberships
  DROP CONSTRAINT IF EXISTS tenant_memberships_role_check;

ALTER TABLE tenant_memberships
  ADD CONSTRAINT tenant_memberships_role_check
  CHECK (role IN ('owner', 'manager', 'cashier', 'kitchen'));
