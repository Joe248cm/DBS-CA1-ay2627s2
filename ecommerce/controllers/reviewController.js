const reviewModel = require("../models/reviewModel.js");

// Type conversion only. Form values arrive as strings. Rules like "1 to 5"
// are enforced in the database. Non-integers become 0, which the DB rejects.
const toInt = (v) => {
  if (v === undefined || v === null || String(v).trim() === "") return null;
  const n = Number(v);
  return Number.isInteger(n) ? n : 0;
};

// RAISE EXCEPTION in a Postgres function arrives with code P0001.
// Those messages are written for users, so pass them through.
const handleError = (res, err) => {
  if (err.code === "P0001") {
    return res.status(400).json({ success: false, message: err.message });
  }
  console.error(err);
  return res.status(500).json({ success: false, message: "Server error." });
};

const createReview = async (req, res) => {
  try {
    const { productId, rating, reviewText } = req.body;
    const reviewId = await reviewModel.createReview(
      req.user.id, toInt(productId), toInt(rating), reviewText ?? null
    );
    res.status(201).json({ success: true, message: "Review created.", reviewId });
  } catch (err) { handleError(res, err); }
};

const getReviews = async (req, res) => {
  try {
    res.json({ success: true, reviews: await reviewModel.getReviews(req.user.id) });
  } catch (err) { handleError(res, err); }
};

const updateReview = async (req, res) => {
  try {
    const { reviewId, rating, reviewText } = req.body;
    await reviewModel.updateReview(req.user.id, toInt(reviewId), toInt(rating), reviewText ?? null);
    res.json({ success: true, message: "Review updated." });
  } catch (err) { handleError(res, err); }
};

const deleteReview = async (req, res) => {
  try {
    await reviewModel.deleteReview(req.user.id, toInt(req.body.reviewId));
    res.json({ success: true, message: "Review and its comments deleted." });
  } catch (err) { handleError(res, err); }
};

module.exports = { createReview, getReviews, updateReview, deleteReview };