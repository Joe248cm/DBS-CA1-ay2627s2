const { query } = require("../config/database");

// Empty filters arrive as null. The casts tell Postgres the type of each null.
const getSaleOrderSummary = async (f) => {
  const result = await query(
    `SELECT * FROM get_sale_order_summary(
       $1::date, $2::date, $3::text, $4::text, $5::text, $6::text, $7::text, $8::text)`,
    [f.startDate, f.endDate, f.productType, f.gender, f.status, f.ageGroup, f.groupBy, f.sortBy]
  );
  return result.rows;
};

module.exports = { getSaleOrderSummary };