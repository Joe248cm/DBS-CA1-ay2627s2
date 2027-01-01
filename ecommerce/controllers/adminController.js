const adminModel = require("../models/adminModel");

// Parsing only: an empty form field becomes null. Rules live in the database function.
const blankToNull = (v) =>
  v === undefined || v === null || String(v).trim() === "" ? null : String(v).trim();

const getSaleOrderSummary = async (req, res) => {
  try {
    const q = req.query;
    const rows = await adminModel.getSaleOrderSummary({
      startDate: blankToNull(q.startDate),
      endDate: blankToNull(q.endDate),
      productType: blankToNull(q.productType),
      gender: blankToNull(q.gender),
      status: blankToNull(q.status),
      ageGroup: blankToNull(q.ageGroup),
      groupBy: blankToNull(q.groupBy) || "none",
      sortBy: blankToNull(q.sortBy) || "order_date",
    });
    res.json({ success: true, rows });
  } catch (err) {
    if (err.code === "P0001") {   // RAISE EXCEPTION from the function
      return res.status(400).json({ success: false, message: err.message });
    }
    if (err.code === "22007" || err.code === "22008") {   // unreadable date text
      return res.status(400).json({ success: false, message: "Invalid date." });
    }
    console.error(err);
    res.status(500).json({ success: false, message: "Server error." });
  }
};

module.exports = { getSaleOrderSummary };