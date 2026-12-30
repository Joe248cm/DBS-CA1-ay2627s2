const commentModel = require("../models/commentModel");

// Type conversion only. The rules live in the database functions.
const toInt = (v) => {
  if (v === undefined || v === null || String(v).trim() === "") return null;
  const n = Number(v);
  return Number.isInteger(n) ? n : 0;
};

// RAISE EXCEPTION in a Postgres function arrives with code P0001.
const handleError = (res, err) => {
  if (err.code === "P0001") {
    return res.status(400).json({ success: false, message: err.message });
  }
  console.error(err);
  return res.status(500).json({ success: false, message: "Server error." });
};

const createComment = async (req, res) => {
  try {
    const { reviewId, parentCommentId, commentText } = req.body;
    const commentId = await commentModel.createComment(
      req.user.id, toInt(reviewId), toInt(parentCommentId), commentText ?? null
    );
    res.status(201).json({ success: true, message: "Comment added.", commentId });
  } catch (err) { handleError(res, err); }
};

const getComments = async (req, res) => {
  try {
    const comments = await commentModel.getComments(toInt(req.params.reviewId));
    res.json({ success: true, comments });
  } catch (err) { handleError(res, err); }
};

const deleteComment = async (req, res) => {
  try {
    const removed = await commentModel.deleteComment(req.user.id, toInt(req.body.commentId));
    const message = removed > 1
      ? `Comment and ${removed - 1} repl${removed === 2 ? "y" : "ies"} deleted.`
      : "Comment deleted.";
    res.json({ success: true, message });
  } catch (err) { handleError(res, err); }
};

module.exports = { createComment, getComments, deleteComment };