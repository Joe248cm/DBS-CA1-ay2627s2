// Retrieve all of the logged-in member's reviews

document.addEventListener("DOMContentLoaded", () => {
    const token = localStorage.getItem("token");
    if (!token) {
        window.location.href = "/auth/login";
        return;
    }
    const username = localStorage.getItem("username") || "User";
    document.getElementById("navUsername").textContent = username;

    loadReviews();
});

async function loadReviews() {
    const list = document.getElementById("reviewList");

    try {
        const data = await api("/api/review/retrieve/all", "GET");

        if (!data.success) {
            list.innerHTML = "";
            showMessage(data.message, "error");
            return;
        }

        if (data.reviews.length === 0) {
            list.innerHTML = '<p class="empty">You have not written any reviews yet.</p>';
            return;
        }

        list.innerHTML = data.reviews.map(renderReview).join("");
    } catch (err) {
        list.innerHTML = "";
        showMessage(err.message, "error");
    }
}

function renderReview(r) {
    const stars = "★".repeat(r.rating) + "☆".repeat(5 - r.rating);
    return `
        <div class="review-item">
            <h2>Review ID: ${r.reviewId}</h2>
            <p>Product Name: ${escapeHtml(r.productName)}</p>
            <p>Rating: <span class="stars">${stars}</span></p>
            <p>Review Text: ${escapeHtml(r.reviewText)}</p>
            <p>Last Updated: ${new Date(r.lastUpdated).toLocaleString()}</p>
            <button onclick="goTo('update', ${r.reviewId})">Update</button>
            <button onclick="goTo('delete', ${r.reviewId})">Delete</button>
        </div>`;
}

// Remember which review was clicked so the update/delete page can pre-fill its id
function goTo(action, reviewId) {
    localStorage.setItem("selectedReviewId", reviewId);
    window.location.href = `/review/${action}`;
}

// Review text is user input, so escape it before putting it into HTML
function escapeHtml(text) {
    const div = document.createElement("div");
    div.textContent = text;
    return div.innerHTML;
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