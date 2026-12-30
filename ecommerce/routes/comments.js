const express = require("express");
const router = express.Router();
const commentController = require("../controllers/commentController");
const { verifyToken } = require("../middleware/auth");

// The member id always comes from the verified token (req.user.id), never the body
router.post("/create", verifyToken, commentController.createComment);
router.get("/retrieve/:reviewId", verifyToken, commentController.getComments);
router.delete("/delete", verifyToken, commentController.deleteComment);

module.exports = router;