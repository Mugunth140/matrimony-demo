// =============================================================================
// DEMO MODE — All payment endpoints return success stubs.
// No real payment gateway is contacted. No credentials needed.
// =============================================================================

import express from "express";
import db from "../../config/db.js";

const router = express.Router();

const BASE_URL = process.env.BASE_URL || "https://demo.sriangalammanmatrimony.com";

/* =========================================================
   💳 INIT PAYMENT — DEMO STUB (no real gateway)
========================================================= */
router.post("/ccavenue-init", async (req, res) => {
  try {
    const { plan, email } = req.body;

    if (!plan || !email) {
      return res.status(400).json({ message: "Missing plan or email" });
    }

    // DEMO: Create a payments record and immediately mark it as success
    const orderId = "DEMO-ORD-" + Date.now();
    const amount = "0.00"; // Free in demo

    // Ensure payments table exists
    await db.promise().query(`
      CREATE TABLE IF NOT EXISTS payments (
        id int NOT NULL AUTO_INCREMENT,
        order_id varchar(100) DEFAULT NULL,
        email varchar(255) DEFAULT NULL,
        plan varchar(50) DEFAULT NULL,
        amount decimal(10,2) DEFAULT NULL,
        status varchar(50) DEFAULT 'Pending',
        created_at timestamp NULL DEFAULT CURRENT_TIMESTAMP,
        PRIMARY KEY (id)
      ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4
    `);

    // Check if already has a successful payment
    const [existing] = await db.promise().query(
      `SELECT * FROM payments WHERE email=? AND status='Success' LIMIT 1`,
      [email]
    );

    if (existing.length > 0) {
      // Already paid — redirect directly
      return res.json({
        demo: true,
        message: "Payment already completed (demo)",
        redirectUrl: `${BASE_URL}/payment-result?status=success`,
      });
    }

    // Insert and mark as success immediately
    await db.promise().query(
      `INSERT INTO payments (order_id, email, plan, amount, status) VALUES (?,?,?,?,?)`,
      [orderId, email, plan, amount, "Success"]
    );

    // Return demo redirect (no CCAvenue form needed)
    res.json({
      demo: true,
      message: "Payment auto-approved (demo mode)",
      redirectUrl: `${BASE_URL}/payment-result?status=success`,
    });
  } catch (err) {
    console.error("Demo Payment Init Error:", err);
    res.status(500).json({ message: "Payment init failed", error: err.message });
  }
});

/* =========================================================
   ✅ SUCCESS CALLBACK — DEMO STUB
========================================================= */
router.all("/ccavenue-success", (req, res) => {
  res.redirect(303, `${BASE_URL}/payment-result?status=success`);
});

/* =========================================================
   ❌ CANCEL CALLBACK — DEMO STUB
========================================================= */
router.all("/ccavenue-cancel", (req, res) => {
  res.set({ "Cache-Control": "no-store" });
  res.redirect(303, `${BASE_URL}/register/step/6?payment=failed`);
});

/* =========================================================
   🔎 VERIFY PAYMENT — DEMO: Always return valid
========================================================= */
router.get("/verify", async (req, res) => {
  try {
    const { email } = req.query;

    if (!email) {
      return res.json({ valid: true, plan: "basic", demo: true });
    }

    // Check if there's a real demo payment record
    const [success] = await db.promise().query(
      `SELECT * FROM payments WHERE email=? AND status='Success' ORDER BY id DESC LIMIT 1`,
      [email]
    );

    if (success.length > 0) {
      return res.json({ valid: true, plan: success[0].plan, demo: true });
    }

    // DEMO: Even without a record, return valid
    return res.json({ valid: true, plan: "basic", demo: true });
  } catch (err) {
    console.error("Verify Error:", err);
    // DEMO: Always return valid
    return res.json({ valid: true, plan: "basic", demo: true });
  }
});

/* =========================================================
   📊 ADMIN — PAYMENT LIST (still works for demo records)
========================================================= */
router.get("/admin/payments", async (req, res) => {
  try {
    // Ensure payments table exists
    await db.promise().query(`
      CREATE TABLE IF NOT EXISTS payments (
        id int NOT NULL AUTO_INCREMENT,
        order_id varchar(100) DEFAULT NULL,
        email varchar(255) DEFAULT NULL,
        plan varchar(50) DEFAULT NULL,
        amount decimal(10,2) DEFAULT NULL,
        status varchar(50) DEFAULT 'Pending',
        created_at timestamp NULL DEFAULT CURRENT_TIMESTAMP,
        PRIMARY KEY (id)
      ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4
    `);

    const [rows] = await db.promise().query(`
      SELECT 
        p.order_id,
        p.email,
        p.plan,
        p.amount,
        p.status,
        p.created_at,
        r.MatriID,
        r.Name
      FROM payments p
      LEFT JOIN register r ON p.email = r.ConfirmEmail
      ORDER BY p.id DESC
    `);

    res.json(rows);
  } catch (err) {
    console.error(err);
    res.status(500).json([]);
  }
});

export default router;
