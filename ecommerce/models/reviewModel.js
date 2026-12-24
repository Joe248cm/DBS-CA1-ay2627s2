const { query } = require("../config/database");

const createReview = async (memberId, productId, rating, reviewText) => {
  const result = await query(
    "SELECT create_review($1, $2, $3, $4) AS review_id",
    [memberId, productId, rating, reviewText]
  );
  return result.rows[0].reviewId; // database.js converts review_id to reviewId
};

const updateReview = async (memberId, reviewId, rating, reviewText) => {
  await query("SELECT update_review($1, $2, $3, $4)", [memberId, reviewId, rating, reviewText]);
};

const deleteReview = async (memberId, reviewId) => {
  await query("SELECT delete_review($1, $2)", [memberId, reviewId]);
};

const getReviews = async (memberId) => {
  const result = await query("SELECT * FROM get_reviews($1)", [memberId]);
  return result.rows;
};

module.exports = { createReview, updateReview, deleteReview, getReviews };