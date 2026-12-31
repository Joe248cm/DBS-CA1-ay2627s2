let allProducts = [];

document.addEventListener("DOMContentLoaded", () => {
  const username = localStorage.getItem("username") || "User";
  document.getElementById("navUsername").textContent = username;

  const token = localStorage.getItem("token");
  if (!token) {
    window.location.href = "/auth/login";
    return;
  }

  const productId = new URLSearchParams(window.location.search).get("id");
  if (productId) {
    loadProductDetail(productId);
  } else {
    loadProducts();
  }
});

const myId = parseInt(localStorage.getItem("memberId"));

// ---------- single product view: product, reviews and comments ----------

async function loadProductDetail(productId) {
  // hide the product list parts of the page
  document.querySelector(".page-header").style.display = "none";
  document.querySelector(".filter-bar").style.display = "none";
  document.querySelector(".stats-bar").style.display = "none";
  document.getElementById("productGrid").style.display = "none";

  const box = document.getElementById("productDetail");
  box.style.display = "block";

  try {
    const data = await api(`/api/product/retrieve/${productId}`, "GET");
    if (!data.success) {
      box.innerHTML = '<a class="detail-back" href="/product/retrieve">← Back to all products</a>';
      showError(data.message);
      return;
    }

    const p = data.product;
    const image = p.imageUrl
      ? `<img class="detail-image" src="${escapeHtml(p.imageUrl)}" alt="${escapeHtml(p.name)}"
              onerror="this.replaceWith(document.createTextNode('🍶'))">`
      : "🍶";

    const reviewsHtml = data.reviews.length === 0
      ? '<p class="empty">No reviews yet.</p>'
      : data.reviews.map(renderReview).join("");

    box.innerHTML = `
      <a class="detail-back" href="/product/retrieve">← Back to all products</a>
      <h2 class="detail-title">Retrieve Single Product</h2>
      <div class="table-scroll">
        <table class="detail-table">
          <tr>
            <th>Name</th><th>Description</th><th>Unit Price</th><th>Country</th>
            <th>Product Type</th><th>Image</th><th>Manufactured On</th>
          </tr>
          <tr>
            <td>${escapeHtml(p.name)}</td>
            <td>${escapeHtml(p.description || "")}</td>
            <td>S$${parseFloat(p.unitPrice).toFixed(2)}</td>
            <td>${escapeHtml(p.country || "")}</td>
            <td>${escapeHtml(p.productType || "")}</td>
            <td class="detail-image-cell">${image}</td>
            <td>${formatDate(p.manufacturedOn)}</td>
          </tr>
        </table>
      </div>
      <button class="btn-review detail-write" onclick="goToReview(${p.id}, '${encodeURIComponent(p.name)}')">
        ✍️ Write a Review
      </button>

      <h3 class="reviews-title">Reviews For This Product</h3>
      ${reviewsHtml}`;

    // load the comment thread under each review
    data.reviews.forEach((r) => loadComments(r.id));
  } catch (err) {
    showError(err.message);
  }
}

function renderReview(r) {
  const stars = "★".repeat(r.rating) + "☆".repeat(5 - r.rating);

  // The review's author cannot add a top-level comment, only reply to others.
  // This is just a convenience: the create_comment function enforces the rule.
  const commentForm = r.memberId === myId
    ? '<p class="note">This is your review. You can reply to other members\' comments below.</p>'
    : `<div class="comment-form">
         <textarea id="text-${r.id}-top" placeholder="Write a comment..."></textarea>
         <button class="btn-small" onclick="window.createComment(${r.id}, null)">Comment</button>
         <div class="form-error" id="error-${r.id}-top"></div>
       </div>`;

  return `
    <div class="review-block">
      <p class="review-user">Member Username: ${escapeHtml(r.memberUsername)}</p>
      <p>Rating: <span class="stars">${stars}</span></p>
      <p>Review Text: ${escapeHtml(r.reviewText)}</p>
      <p>Last Updated: ${formatDate(r.updatedAt)}</p>
      <div class="comments" id="comments-${r.id}">Loading comments...</div>
      ${commentForm}
    </div>`;
}

// get_comments returns the thread already in display order with a depth,
// so nesting is just an indent per level.
async function loadComments(reviewId) {
  const box = document.getElementById(`comments-${reviewId}`);
  try {
    const data = await api(`/api/comment/retrieve/${reviewId}`, "GET");
    if (!data.success) {
      box.textContent = data.message;
      return;
    }
    if (data.comments.length === 0) {
      box.innerHTML = '<p class="empty">No comments yet.</p>';
      return;
    }
    box.innerHTML = data.comments.map((c) => `
      <div class="comment" style="margin-left:${Math.min(c.depth, 6) * 24}px">
        <div class="comment-header">
          <strong>${escapeHtml(c.username)}</strong>
          <span class="comment-date">${formatDate(c.createdAt)}</span>
        </div>
        <p>${escapeHtml(c.commentText)}</p>
        <div class="comment-actions">
          <button class="btn-link" onclick="showReplyBox(${reviewId}, ${c.commentId})">Reply</button>
          ${c.memberId === myId
            ? `<button class="btn-link danger" onclick="deleteComment(${c.commentId}, ${reviewId})">Delete</button>`
            : ""}
        </div>
        <div class="form-error" id="delete-error-${c.commentId}"></div>
        <div class="reply-slot" id="reply-${c.commentId}"></div>
      </div>`).join("");
  } catch (err) {
    box.textContent = err.message;
  }
}

// Click Reply to open a small form under that comment, click again to close it
function showReplyBox(reviewId, commentId) {
  const slot = document.getElementById(`reply-${commentId}`);
  if (slot.innerHTML.trim()) {
    slot.innerHTML = "";
    return;
  }
  slot.innerHTML = `
    <div class="comment-form">
      <textarea id="text-${reviewId}-${commentId}" placeholder="Write a reply..."></textarea>
      <button class="btn-small" onclick="window.createComment(${reviewId}, ${commentId})">Reply</button>
      <div class="form-error" id="error-${reviewId}-${commentId}"></div>
    </div>`;
}

// parentId is null for a top-level comment, or the comment being replied to.
// All validation (own review, empty text, wrong review) happens in create_comment.
async function createComment(reviewId, parentId) {
  const key = `${reviewId}-${parentId ?? "top"}`;
  const textEl = document.getElementById(`text-${key}`);
  const errorEl = document.getElementById(`error-${key}`);
  errorEl.textContent = "";

  try {
    const data = await api("/api/comment/create", "POST", {
      reviewId,
      parentCommentId: parentId,
      commentText: textEl.value,
    });
    if (data.success) {
      textEl.value = "";
      await loadComments(reviewId);
    } else {
      errorEl.textContent = data.message;   // message comes from the database function
    }
  } catch (err) {
    errorEl.textContent = err.message;
  }
}

// The database only lets the comment's author delete it, and removes its replies too
async function deleteComment(commentId, reviewId) {
  if (!confirm("Delete this comment? Any replies to it will be deleted too.")) return;

  const errorEl = document.getElementById(`delete-error-${commentId}`);
  try {
    const data = await api("/api/comment/delete", "DELETE", { commentId });
    if (data.success) {
      await loadComments(reviewId);
    } else {
      errorEl.textContent = data.message;
    }
  } catch (err) {
    errorEl.textContent = err.message;
  }
}

// ---------- helpers ----------

async function api(url, method, body) {
  const res = await fetch(url, {
    method,
    headers: {
      "Content-Type": "application/json",
      Authorization: `Bearer ${localStorage.getItem("token")}`,
    },
    body: body ? JSON.stringify(body) : undefined,
  });

  if (res.status === 401 || res.status === 403) {
    localStorage.clear();
    window.location.href = "/auth/login";
    throw new Error("Session expired. Please log in again.");
  }

  const text = await res.text();
  try {
    return JSON.parse(text);
  } catch {
    throw new Error(`Server returned ${res.status} instead of JSON.`);
  }
}

function escapeHtml(text) {
  const div = document.createElement("div");
  div.textContent = text;
  return div.innerHTML;
}

function formatDate(value) {
  const d = new Date(value);
  return value && !isNaN(d) ? d.toLocaleString() : "—";
}

async function loadProducts() {
  const token = localStorage.getItem("token");
  try {
    const res = await fetch("/api/product/retrieve/all", {
      headers: { Authorization: `Bearer ${token}` },
    });
    const data = await res.json();
    if (data.success) {
      allProducts = data.products;
      renderProducts(allProducts);
    } else {
      showError(data.message);
    }
  } catch (err) {
    showError("Failed to load products. Please try again.");
  }
}

function renderProducts(products) {
  const grid = document.getElementById("productGrid");
  const countEl = document.getElementById("productCount");

  countEl.textContent = `Showing ${products.length} product${products.length !== 1 ? "s" : ""}`;

  if (products.length === 0) {
    grid.innerHTML = `
      <div class="no-results">
        <div class="no-results-icon">🔍</div>
        <h3>No products found</h3>
        <p>Try adjusting your search or filter.</p>
      </div>`;
    return;
  }

  grid.innerHTML = products.map((p) => {
    const stockClass = p.stockQuantity === 0 ? "out" : p.stockQuantity < 20 ? "low" : "";
    const stockLabel = p.stockQuantity === 0 ? "Out of Stock" : `${p.stockQuantity} in stock`;
    return `
      <div class="product-card">
        <div class="product-image-wrapper">
          <div class="product-image-placeholder">🍶</div>
          <span class="product-type-badge">${p.productType || "Bottle"}</span>
        </div>
        <div class="product-body">
          <div class="product-name">${p.name}</div>
          <div class="product-description">${p.description || "No description available."}</div>
          <div class="product-country">🌏 Made in ${p.country || "N/A"}</div>
          <div class="product-meta">
            <span class="product-price">S$${parseFloat(p.unitPrice).toFixed(2)}</span>
            <span class="product-stock ${stockClass}">${stockLabel}</span>
          </div>
          <button class="btn-review" onclick="goToReview(${p.id}, '${encodeURIComponent(p.name)}')">
            ✍️ Write a Review
          </button>
          <a class="btn-view" href="/product/retrieve?id=${p.id}">💬 View Reviews</a>
        </div>
      </div>`;
  }).join("");
}

function filterProducts() {
  const search = document.getElementById("searchInput").value.toLowerCase();
  const category = document.getElementById("categoryFilter").value;
  const sort = document.getElementById("sortFilter").value;

  let filtered = allProducts.filter((p) => {
    const matchSearch =
      p.name.toLowerCase().includes(search) ||
      (p.description && p.description.toLowerCase().includes(search));
    const matchCategory = !category || p.productType === category;
    return matchSearch && matchCategory;
  });

  if (sort === "price-asc") filtered.sort((a, b) => a.unitPrice - b.unitPrice);
  else if (sort === "price-desc") filtered.sort((a, b) => b.unitPrice - a.unitPrice);
  else if (sort === "name-asc") filtered.sort((a, b) => a.name.localeCompare(b.name));

  renderProducts(filtered);
}

function goToReview(productId, productName) {
  localStorage.setItem("selectedProductId", productId);
  localStorage.setItem("selectedProductName", decodeURIComponent(productName));
  window.location.href = "/review/create";
}

function logout() {
  localStorage.clear();
  window.location.href = "/auth/login";
}

function showError(msg) {
  const el = document.getElementById("message");
  el.textContent = msg;
  el.className = "message error";
}