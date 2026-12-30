const { query } = require("../config/database");

const createComment = async (memberId, reviewId, parentCommentId, commentText) => {
  const result = await query(
    "SELECT create_comment($1, $2, $3, $4) AS comment_id",
    [memberId, reviewId, parentCommentId, commentText]
  );
  return result.rows[0].commentId;
};

const getComments = async (reviewId) => {
  const result = await query("SELECT * FROM get_comments($1)", [reviewId]);
  return result.rows;
};

// Returns how many comments were removed (the comment plus its replies)
const deleteComment = async (memberId, commentId) => {
  const result = await query("SELECT delete_comment($1, $2) AS removed", [memberId, commentId]);
  return result.rows[0].removed;
};

module.exports = { createComment, getComments, deleteComment };