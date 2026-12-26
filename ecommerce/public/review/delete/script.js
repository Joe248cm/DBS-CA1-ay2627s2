// Delete review page (the database also deletes the comments on the review)

document.addEventListener("DOMContentLoaded", () => {
    const token = localStorage.getItem("token");
    if (!token) {
        window.location.href = "/auth/login";
        return;
    }
    const username = localStorage.getItem("username") || "User";
    document.getElementById("navUsername").textContent = username;

    const reviewId = localStorage.getItem("selectedReviewId");
    if (reviewId) document.getElementById("reviewId").value = reviewId;

    document.getElementById("reviewForm").addEventListener("submit", deleteReview);
});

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