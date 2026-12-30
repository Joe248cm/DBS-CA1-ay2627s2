// Delete review page (the database also deletes the comments on the review)

document.addEventListener("DOMContentLoaded", () => {
    const token = localStorage.getItem("token");
    if (!token) {
        window.location.href = "/auth/login";
        return;
    }
    const username = localStorage.getItem("username") || "User";
    document.getElementById("navUsername").textContent = username;

    // No review chosen (for example the URL was typed in), so go back to the list
    const reviewId = localStorage.getItem("selectedReviewId");
    if (!reviewId) {
        window.location.href = "/review/retrieve/all";
        return;
    }
    document.getElementById("reviewId").value = reviewId;
    loadReview(reviewId);

    document.getElementById("reviewForm").addEventListener("submit", deleteReview);
    document.getElementById("cancelBtn").addEventListener("click", () => {
        localStorage.removeItem("selectedReviewId");
        window.location.href = "/review/retrieve/all";
    });
});

// Fills the page with the review being edited: product image and name, rating and text
async function loadReview(reviewId) {
    try {
        const list = await api("/api/review/retrieve/all", "GET");
        const review = list.success && list.reviews.find((r) => String(r.reviewId) === String(reviewId));

        if (!review) {
            window.location.href = "/review/retrieve/all";
            return;
        }

        document.getElementById("pageTitle").textContent = `Delete Review for ${review.productName}`;

        const stars = "★".repeat(review.rating) + "☆".repeat(5 - review.rating);
        document.getElementById("reviewDetails").innerHTML = `
            <p>Rating: <span class="stars">${stars}</span></p>
            <p>Review Text: ${escapeHtml(review.reviewText)}</p>
            <p>Last Updated: ${new Date(review.lastUpdated).toLocaleString()}</p>`;

        const data = await api(`/api/product/retrieve/${review.productId}`, "GET");
        if (data.success && data.product.imageUrl) {
            const icon = document.getElementById("productIcon");
            const img = document.createElement("img");
            img.src = data.product.imageUrl;
            img.alt = review.productName;
            img.onerror = () => { icon.textContent = "🍶"; };
            icon.replaceChildren(img);
        }
    } catch (err) {
        showMessage(err.message, "error");
    }
}

// Review text is user input, so escape it before putting it into HTML
function escapeHtml(text) {
    const div = document.createElement("div");
    div.textContent = text;
    return div.innerHTML;
}

// Ownership is checked by the delete_review database function.
// Comments and replies are removed by the ON DELETE CASCADE foreign keys.
async function deleteReview(e) {
    e.preventDefault();
    if (!confirm("Delete this review and all comments on it?")) return;

    const button = e.target.querySelector("button[type='submit']");
    button.disabled = true;

    try {
        const data = await api("/api/review/delete", "DELETE", {
            reviewId: document.getElementById("reviewId").value,
        });

        if (data.success) {
            showMessage(data.message + " Redirecting to your reviews...", "success");
            localStorage.removeItem("selectedReviewId");
            setTimeout(() => { window.location.href = "/review/retrieve/all"; }, 1200);
            return;
        }
        showMessage(data.message, "error");
    } catch (err) {
        showMessage(err.message, "error");
    }
    button.disabled = false;
}

// ---------- helpers ----------

function logout() {
    localStorage.clear();
    window.location.href = "/auth/login";
}

function showMessage(msg, type) {
    const el = document.getElementById("message");
    el.textContent = msg;
    el.className = `message ${type}`;
}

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