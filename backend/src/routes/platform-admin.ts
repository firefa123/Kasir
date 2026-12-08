import { randomBytes, timingSafeEqual } from "node:crypto";
import argon2 from "argon2";
import type { FastifyPluginAsync } from "fastify";
import type { Pool } from "pg";
import { z } from "zod";

interface Options { pool: Pool; bootstrapToken: string; }
const credentials = z.object({
  email: z.string().trim().email().max(254),
  password: z.string().min(12).max(128),
  displayName: z.string().trim().min(2).max(120).optional(),
});
function tokenMatches(provided: string, expected: string): boolean {
  const a = Buffer.from(provided); const b = Buffer.from(expected);
  return a.length === b.length && timingSafeEqual(a, b);
}
async function authorize(app: any, request: any, reply: any, pool: Pool) {
  try { await request.jwtVerify(); } catch { return reply.code(401).send({ error: "unauthorized" }); }
  if (request.user?.scope !== "platform_admin" || typeof request.user?.sub !== "string") {
    return reply.code(403).send({ error: "platform_admin_required" });
  }
  const result = await pool.query(
    "SELECT 1 FROM platform_admins pa JOIN users u ON u.id = pa.user_id WHERE pa.user_id = $1 AND pa.status = 'active' AND u.status = 'active'",
    [request.user.sub],
  );
  if (!result.rowCount) return reply.code(403).send({ error: "platform_admin_inactive" });
}
export const platformAdminRoutes: FastifyPluginAsync<Options> = async (app, options) => {
  const guard = (request: any, reply: any) => authorize(app, request, reply, options.pool);
  app.post("/auth/bootstrap", async (request, reply) => {
    const provided = request.headers["x-platform-bootstrap-token"];
    if (typeof provided !== "string" || !tokenMatches(provided, options.bootstrapToken)) {
      return reply.code(401).send({ error: "unauthorized" });
    }
    const parsed = credentials.safeParse(request.body);
    if (!parsed.success) return reply.code(400).send({ error: "invalid_request" });
    const email = parsed.data.email.toLowerCase();
    const hash = await argon2.hash(parsed.data.password, { type: argon2.argon2id });
    const client = await options.pool.connect();
    try {
      await client.query("BEGIN");
      await client.query("SELECT pg_advisory_xact_lock($1)", [81726355]);
      const existing = await client.query("SELECT 1 FROM platform_admins LIMIT 1");
      if (existing.rowCount) { await client.query("ROLLBACK"); return reply.code(409).send({ error: "platform_bootstrap_completed" }); }
      const user = await client.query<{id:string}>(
        "INSERT INTO users (email, password_hash, display_name) VALUES ($1,$2,$3) RETURNING id::text AS id",
        [email, hash, parsed.data.displayName ?? email],
      );
      await client.query("INSERT INTO platform_admins (user_id) VALUES ($1)", [user.rows[0]!.id]);
      await client.query("INSERT INTO platform_admin_audit_logs (actor_user_id,action,resource_type,resource_id,changes) VALUES ($1,'platform_admin.bootstrap','platform_admin',$1,$2::jsonb)", [user.rows[0]!.id, JSON.stringify({email})]);
      await client.query("COMMIT");
      return reply.code(201).send({ id: user.rows[0]!.id, email, status: "active" });
    } catch (error) {
      await client.query("ROLLBACK").catch(() => undefined);
      if ((error as {code?:string}).code === "23505") return reply.code(409).send({error:"email_already_exists"});
      app.log.error({err:error}, "Platform admin bootstrap failed");
      return reply.code(500).send({error:"internal_error"});
    } finally { client.release(); }
  });
  app.post("/auth/login", async (request, reply) => {
    const parsed = z.object({email:z.string().trim().email().max(254),password:z.string().min(1).max(128)}).safeParse(request.body);
    if (!parsed.success) return reply.code(400).send({error:"invalid_request"});
    const result = await options.pool.query<{id:string;email:string;display_name:string;password_hash:string}>(
      "SELECT u.id::text AS id,u.email,u.display_name,u.password_hash FROM users u JOIN platform_admins pa ON pa.user_id=u.id WHERE lower(u.email)=lower($1) AND u.status='active' AND pa.status='active' LIMIT 1",
      [parsed.data.email],
    );
    const user = result.rows[0];
    if (!user || !(await argon2.verify(user.password_hash, parsed.data.password).catch(()=>false))) {
      return reply.code(401).send({error:"invalid_credentials"});
    }
    const accessToken = app.jwt.sign({ sub:user.id, scope:"platform_admin" } as never, {expiresIn:"15m"});
    return reply.code(200).send({accessToken,expiresIn:900,user:{id:user.id,email:user.email,displayName:user.display_name},scope:"platform_admin"});
  });
  app.post("/tenants", { preHandler: guard }, async (request, reply) => {
    const parsed = z.object({name:z.string().trim().min(2).max(120)}).safeParse(request.body);
    if (!parsed.success) return reply.code(400).send({error:"invalid_request"});
    const client = await options.pool.connect();
    try {
      await client.query("BEGIN");
      const created = await client.query<{id:string;name:string;status:string;created_at:string}>(
        "INSERT INTO tenants (name) VALUES ($1) RETURNING id::text AS id,name,status,created_at",
        [parsed.data.name],
      );
      const tenant = created.rows[0]!;
      await client.query(
        "INSERT INTO platform_admin_audit_logs (actor_user_id,action,resource_type,resource_id,changes) VALUES ($1,'platform_admin.tenant.create','tenant',$2,$3::jsonb)",
        [request.user.sub,tenant.id,JSON.stringify({name:tenant.name,status:tenant.status})],
      );
      await client.query("COMMIT");
      return reply.code(201).send({tenant});
    } catch (error) {
      await client.query("ROLLBACK").catch(()=>undefined);
      request.log.error({err:error},"Platform tenant creation failed");
      return reply.code(500).send({error:"internal_error"});
    } finally { client.release(); }
  });
  app.patch("/tenants/:tenantId/status", { preHandler: guard }, async (request, reply) => {
    const params = z.object({tenantId:z.string().uuid()}).safeParse(request.params);
    const body = z.object({status:z.enum(["active","suspended"])}).safeParse(request.body);
    if (!params.success || !body.success) return reply.code(400).send({error:"invalid_request"});
    const client = await options.pool.connect();
    try {
      await client.query("BEGIN");
      const updated = await client.query<{id:string;name:string;status:string}>(
        "UPDATE tenants SET status=$2,updated_at=now() WHERE id=$1 RETURNING id::text AS id,name,status",
        [params.data.tenantId,body.data.status],
      );
      if (!updated.rowCount) { await client.query("ROLLBACK"); return reply.code(404).send({error:"tenant_not_found"}); }
      await client.query(
        "INSERT INTO platform_admin_audit_logs (actor_user_id,action,resource_type,resource_id,changes) VALUES ($1,'platform_admin.tenant.status','tenant',$2,$3::jsonb)",
        [request.user.sub,updated.rows[0]!.id,JSON.stringify({status:body.data.status})],
      );
      await client.query("COMMIT");
      return {tenant:updated.rows[0]};
    } catch (error) {
      await client.query("ROLLBACK").catch(()=>undefined);
      request.log.error({err:error},"Platform tenant status update failed");
      return reply.code(500).send({error:"internal_error"});
    } finally { client.release(); }
  });
  app.post("/outlets", { preHandler: guard }, async (request, reply) => {
    const parsed = z.object({
      tenantId:z.string().uuid(),
      code:z.string().trim().regex(/^[A-Za-z0-9_-]{2,32}$/),
      name:z.string().trim().min(2).max(120),
      address:z.string().trim().max(500).optional(),
      latitude:z.number().min(-90).max(90).optional(),
      longitude:z.number().min(-180).max(180).optional(),
      geofenceRadiusM:z.number().int().min(25).max(2000).default(100),
    }).refine(v=>(v.latitude===undefined)===(v.longitude===undefined)).safeParse(request.body);
    if (!parsed.success) return reply.code(400).send({error:"invalid_request"});
    const v=parsed.data;
    const client=await options.pool.connect();
    try {
      await client.query("BEGIN");
      const created=await client.query<{id:string;tenant_id:string;code:string;name:string;status:string}>(
        "INSERT INTO outlets (tenant_id,code,name,address,latitude,longitude,geofence_radius_m) SELECT t.id,$2,$3,$4,$5,$6,$7 FROM tenants t WHERE t.id=$1 AND t.status='active' RETURNING id::text AS id,tenant_id::text AS tenant_id,code,name,status",
        [v.tenantId,v.code,v.name,v.address??null,v.latitude??null,v.longitude??null,v.geofenceRadiusM],
      );
      if (!created.rowCount) { await client.query("ROLLBACK"); return reply.code(404).send({error:"active_tenant_not_found"}); }
      const outlet=created.rows[0]!;
      await client.query(
        "INSERT INTO platform_admin_audit_logs (actor_user_id,action,resource_type,resource_id,changes) VALUES ($1,'platform_admin.outlet.create','outlet',$2,$3::jsonb)",
        [request.user.sub,outlet.id,JSON.stringify({tenantId:outlet.tenant_id,code:outlet.code,name:outlet.name,geofenceRadiusM:v.geofenceRadiusM})],
      );
      await client.query("COMMIT");
      return reply.code(201).send({outlet});
    } catch (error) {
      await client.query("ROLLBACK").catch(()=>undefined);
      if ((error as {code?:string}).code==="23505") return reply.code(409).send({error:"outlet_code_exists"});
      request.log.error({err:error},"Platform outlet creation failed");
      return reply.code(500).send({error:"internal_error"});
    } finally { client.release(); }
  });
  app.patch("/outlets/:outletId/status", { preHandler: guard }, async (request, reply) => {
    const params=z.object({outletId:z.string().uuid()}).safeParse(request.params);
    const body=z.object({status:z.enum(["active","inactive"])}).safeParse(request.body);
    if (!params.success||!body.success) return reply.code(400).send({error:"invalid_request"});
    const client=await options.pool.connect();
    try {
      await client.query("BEGIN");
      const updated=await client.query<{id:string;tenant_id:string;name:string;status:string}>(
        "UPDATE outlets SET status=$2,updated_at=now() WHERE id=$1 RETURNING id::text AS id,tenant_id::text AS tenant_id,name,status",
        [params.data.outletId,body.data.status],
      );
      if (!updated.rowCount) { await client.query("ROLLBACK"); return reply.code(404).send({error:"outlet_not_found"}); }
      await client.query(
        "INSERT INTO platform_admin_audit_logs (actor_user_id,action,resource_type,resource_id,changes) VALUES ($1,'platform_admin.outlet.status','outlet',$2,$3::jsonb)",
        [request.user.sub,updated.rows[0]!.id,JSON.stringify({tenantId:updated.rows[0]!.tenant_id,status:body.data.status})],
      );
      await client.query("COMMIT");
      return {outlet:updated.rows[0]};
    } catch (error) {
      await client.query("ROLLBACK").catch(()=>undefined);
      request.log.error({err:error},"Platform outlet status update failed");
      return reply.code(500).send({error:"internal_error"});
    } finally { client.release(); }
  });
  app.get("/overview", { preHandler: guard }, async () => {
    const result = await options.pool.query(
      "SELECT (SELECT count(*)::int FROM tenants) AS tenants_total, (SELECT count(*)::int FROM tenants WHERE status='active') AS tenants_active, (SELECT count(*)::int FROM outlets) AS outlets_total, (SELECT count(*)::int FROM outlets WHERE status='active') AS outlets_active, (SELECT count(*)::int FROM sync_receipts WHERE created_at >= now()-interval '24 hours') AS sync_events_24h, (SELECT count(*)::int FROM audit_logs WHERE created_at >= now()-interval '24 hours') AS audit_events_24h"
    );
    return {overview:result.rows[0]};
  });
  app.get("/tenants", { preHandler: guard }, async (request, reply) => {
    const parsed = z.object({limit:z.coerce.number().int().min(1).max(100).default(50),offset:z.coerce.number().int().min(0).max(100000).default(0)}).safeParse(request.query);
    if (!parsed.success) return reply.code(400).send({error:"invalid_request"});
    const q = parsed.data;
    const rows = await options.pool.query("SELECT t.id::text AS id,t.name,t.status,t.created_at,(SELECT count(*)::int FROM outlets o WHERE o.tenant_id=t.id) AS outlet_count FROM tenants t ORDER BY t.created_at DESC LIMIT $1 OFFSET $2",[q.limit,q.offset]);
    return {tenants:rows.rows,limit:q.limit,offset:q.offset};
  });
  app.get("/outlets", { preHandler: guard }, async (request, reply) => {
    const parsed = z.object({tenantId:z.string().uuid().optional(),limit:z.coerce.number().int().min(1).max(100).default(50),offset:z.coerce.number().int().min(0).max(100000).default(0)}).safeParse(request.query);
    if (!parsed.success) return reply.code(400).send({error:"invalid_request"});
    const q = parsed.data;
    const rows = await options.pool.query("SELECT o.id::text AS id,o.tenant_id::text AS tenant_id,t.name AS tenant_name,o.code,o.name,o.status,o.latitude::float8 AS latitude,o.longitude::float8 AS longitude,o.geofence_radius_m,o.created_at FROM outlets o JOIN tenants t ON t.id=o.tenant_id WHERE ($1::uuid IS NULL OR o.tenant_id=$1) ORDER BY o.created_at DESC LIMIT $2 OFFSET $3",[q.tenantId ?? null,q.limit,q.offset]);
    return {outlets:rows.rows,limit:q.limit,offset:q.offset};
  });
  app.get("/audit-logs", { preHandler: guard }, async (request, reply) => {
    const parsed = z.object({tenantId:z.string().uuid().optional(),limit:z.coerce.number().int().min(1).max(100).default(50),offset:z.coerce.number().int().min(0).max(100000).default(0)}).safeParse(request.query);
    if (!parsed.success) return reply.code(400).send({error:"invalid_request"});
    const q = parsed.data;
    const rows = await options.pool.query("SELECT id::text AS id,tenant_id::text AS tenant_id,outlet_id::text AS outlet_id,actor_user_id::text AS actor_user_id,action,resource_type,resource_id,changes,created_at FROM audit_logs WHERE ($1::uuid IS NULL OR tenant_id=$1) UNION ALL SELECT id::text AS id,tenant_id::text AS tenant_id,outlet_id::text AS outlet_id,actor_user_id::text AS actor_user_id,action,resource_type,resource_id,changes,created_at FROM platform_admin_audit_logs WHERE ($1::uuid IS NULL OR tenant_id=$1) ORDER BY created_at DESC LIMIT $2 OFFSET $3",[q.tenantId ?? null,q.limit,q.offset]);
    return {auditLogs:rows.rows,limit:q.limit,offset:q.offset};
  });
  app.get("/sync-status", { preHandler: guard }, async (request, reply) => {
    const parsed = z.object({tenantId:z.string().uuid().optional(),limit:z.coerce.number().int().min(1).max(100).default(50)}).safeParse(request.query);
    if (!parsed.success) return reply.code(400).send({error:"invalid_request"});
    const q = parsed.data;
    const [receipts,devices] = await Promise.all([
      options.pool.query("SELECT tenant_id::text AS tenant_id,count(*)::int AS events,count(*) FILTER (WHERE created_at >= now()-interval '1 hour')::int AS events_last_hour,max(created_at) AS last_event_at FROM sync_receipts WHERE ($1::uuid IS NULL OR tenant_id=$1) GROUP BY tenant_id ORDER BY max(created_at) DESC LIMIT $2",[q.tenantId ?? null,q.limit]),
      options.pool.query("SELECT tenant_id::text AS tenant_id,count(*)::int AS registered_devices FROM sync_devices WHERE ($1::uuid IS NULL OR tenant_id=$1) GROUP BY tenant_id LIMIT $2",[q.tenantId ?? null,q.limit])
    ]);
    return {syncStatus:receipts.rows,devices:devices.rows,asOf:new Date().toISOString()};
  });

  const subscriptionBody = z.object({
    plan: z.enum(["trial", "basic", "pro", "enterprise"]),
    status: z.enum(["trialing", "active", "past_due", "cancelled"]),
    maxOutlets: z.number().int().min(1).max(1000),
    features: z.record(z.string().regex(/^[a-z0-9_]{2,40}$/), z.boolean()).default({}),
    periodEnd: z.string().regex(/^\d{4}-\d{2}-\d{2}$/),
  });
  const dateString = z.string().regex(/^\d{4}-\d{2}-\d{2}$/);

  app.get("/tenants/:tenantId/subscription", { preHandler: guard }, async (request, reply) => {
    const params = z.object({ tenantId: z.string().uuid() }).safeParse(request.params);
    if (!params.success) return reply.code(400).send({ error: "invalid_request" });
    const result = await options.pool.query(
      "SELECT tenant_id::text AS \"tenantId\", plan, status, max_outlets AS \"maxOutlets\", features, " +
        "current_period_start AS \"periodStart\", current_period_end AS \"periodEnd\" " +
        "FROM tenant_subscriptions WHERE tenant_id = $1",
      [params.data.tenantId],
    );
    return { subscription: result.rows[0] ?? null };
  });

  app.put("/tenants/:tenantId/subscription", { preHandler: guard }, async (request, reply) => {
    const params = z.object({ tenantId: z.string().uuid() }).safeParse(request.params);
    const body = subscriptionBody.safeParse(request.body);
    if (!params.success || !body.success) return reply.code(400).send({ error: "invalid_request" });
    const client = await options.pool.connect();
    try {
      await client.query("BEGIN");
      const tenant = await client.query("SELECT 1 FROM tenants WHERE id = $1", [params.data.tenantId]);
      if (!tenant.rowCount) { await client.query("ROLLBACK"); return reply.code(404).send({ error: "tenant_not_found" }); }
      const saved = await client.query(
        "INSERT INTO tenant_subscriptions (tenant_id, plan, status, max_outlets, features, current_period_end) " +
          "VALUES ($1, $2, $3, $4, $5::jsonb, $6::date) " +
          "ON CONFLICT (tenant_id) DO UPDATE SET plan = EXCLUDED.plan, status = EXCLUDED.status, " +
          "max_outlets = EXCLUDED.max_outlets, features = EXCLUDED.features, " +
          "current_period_end = EXCLUDED.current_period_end, updated_at = now() " +
          "RETURNING tenant_id::text AS \"tenantId\", plan, status, max_outlets AS \"maxOutlets\", features, " +
          "current_period_start AS \"periodStart\", current_period_end AS \"periodEnd\"",
        [params.data.tenantId, body.data.plan, body.data.status, body.data.maxOutlets, JSON.stringify(body.data.features), body.data.periodEnd],
      );
      await client.query(
        "INSERT INTO platform_admin_audit_logs (actor_user_id,action,resource_type,resource_id,changes) VALUES ($1,'platform_admin.subscription.update','tenant',$2,$3::jsonb)",
        [request.user.sub, params.data.tenantId, JSON.stringify(body.data)],
      );
      await client.query("COMMIT");
      return { subscription: saved.rows[0] };
    } catch (error) {
      await client.query("ROLLBACK").catch(() => undefined);
      request.log.error({ err: error }, "Platform subscription update failed");
      return reply.code(500).send({ error: "internal_error" });
    } finally { client.release(); }
  });

  app.get("/billing/invoices", { preHandler: guard }, async (request, reply) => {
    const query = z.object({ tenantId: z.string().uuid().optional() }).safeParse(request.query);
    if (!query.success) return reply.code(400).send({ error: "invalid_request" });
    const result = await options.pool.query(
      "SELECT id::text AS id, tenant_id::text AS \"tenantId\", invoice_number AS \"invoiceNumber\", amount_idr::text AS \"amountIdr\", " +
        "period_start AS \"periodStart\", period_end AS \"periodEnd\", status, paid_at AS \"paidAt\", created_at AS \"createdAt\" " +
        "FROM billing_invoices WHERE ($1::uuid IS NULL OR tenant_id = $1::uuid) ORDER BY created_at DESC LIMIT 100",
      [query.data.tenantId ?? null],
    );
    return { invoices: result.rows };
  });

  app.post("/tenants/:tenantId/invoices", { preHandler: guard }, async (request, reply) => {
    const params = z.object({ tenantId: z.string().uuid() }).safeParse(request.params);
    const body = z.object({
      amountIdr: z.number().int().min(0).max(1_000_000_000_000),
      periodStart: dateString,
      periodEnd: dateString,
    }).safeParse(request.body);
    if (!params.success || !body.success || body.data.periodEnd < body.data.periodStart) {
      return reply.code(400).send({ error: "invalid_request" });
    }
    const client = await options.pool.connect();
    try {
      await client.query("BEGIN");
      const tenant = await client.query("SELECT 1 FROM tenants WHERE id = $1", [params.data.tenantId]);
      if (!tenant.rowCount) { await client.query("ROLLBACK"); return reply.code(404).send({ error: "tenant_not_found" }); }
      const number = "INV-" + body.data.periodStart.replaceAll("-", "") + "-" + randomBytes(3).toString("hex").toUpperCase();
      const created = await client.query(
        "INSERT INTO billing_invoices (tenant_id, invoice_number, amount_idr, period_start, period_end) " +
          "VALUES ($1, $2, $3, $4::date, $5::date) " +
          "RETURNING id::text AS id, invoice_number AS \"invoiceNumber\", amount_idr::text AS \"amountIdr\", status",
        [params.data.tenantId, number, body.data.amountIdr, body.data.periodStart, body.data.periodEnd],
      );
      await client.query(
        "INSERT INTO platform_admin_audit_logs (actor_user_id,action,resource_type,resource_id,changes) VALUES ($1,'platform_admin.invoice.create','invoice',$2,$3::jsonb)",
        [request.user.sub, created.rows[0]!.id, JSON.stringify({ tenantId: params.data.tenantId, ...body.data })],
      );
      await client.query("COMMIT");
      return reply.code(201).send({ invoice: created.rows[0] });
    } catch (error) {
      await client.query("ROLLBACK").catch(() => undefined);
      request.log.error({ err: error }, "Platform invoice creation failed");
      return reply.code(500).send({ error: "internal_error" });
    } finally { client.release(); }
  });

  app.patch("/invoices/:invoiceId/status", { preHandler: guard }, async (request, reply) => {
    const params = z.object({ invoiceId: z.string().uuid() }).safeParse(request.params);
    const body = z.object({ status: z.enum(["paid", "void"]) }).safeParse(request.body);
    if (!params.success || !body.success) return reply.code(400).send({ error: "invalid_request" });
    const client = await options.pool.connect();
    try {
      await client.query("BEGIN");
      const updated = await client.query(
        "UPDATE billing_invoices SET status = $2, paid_at = CASE WHEN $2 = 'paid' THEN now() ELSE NULL END " +
          "WHERE id = $1 AND status = 'unpaid' RETURNING id::text AS id, status",
        [params.data.invoiceId, body.data.status],
      );
      if (!updated.rowCount) { await client.query("ROLLBACK"); return reply.code(409).send({ error: "invoice_not_unpaid_or_missing" }); }
      await client.query(
        "INSERT INTO platform_admin_audit_logs (actor_user_id,action,resource_type,resource_id,changes) VALUES ($1,'platform_admin.invoice.status','invoice',$2,$3::jsonb)",
        [request.user.sub, params.data.invoiceId, JSON.stringify({ status: body.data.status })],
      );
      await client.query("COMMIT");
      return { invoice: updated.rows[0] };
    } catch (error) {
      await client.query("ROLLBACK").catch(() => undefined);
      request.log.error({ err: error }, "Platform invoice status update failed");
      return reply.code(500).send({ error: "internal_error" });
    } finally { client.release(); }
  });
};
