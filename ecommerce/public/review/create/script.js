// Create review page

document.addEventListener("DOMContentLoaded", () => {
    const token = localStorage.getItem("token");
    if (!token) {
        window.location.href = "/auth/login";
        return;
    }
    const username = localStorage.getItem("username") || "User";
    document.getElementById("navUsername").textContent = username;

    const productId = localStorage.getItem("selectedProductId");

    // No product chosen (for example the page was opened by typing the URL),
    // so send the member to the product page to pick one
    if (!productId) {
        window.location.href = "/product/retrieve";
        return;
    }

    document.getElementById("productId").value = productId;
    showProduct(productId);

    document
        .getElementById("reviewForm")
        .addEventListener("submit", createReview);

    // Update the title and image if the member types a different product id
    document
        .getElementById("productId")
        .addEventListener("change", (e) => showProduct(e.target.value));

    document
        .getElementById("reviewForm")
        .addEventListener("submit", createReview);
    document.getElementById("cancelBtn").addEventListener("click", () => {
        localStorage.removeItem("selectedReviewId");
        window.location.href = "/review/retrieve/all";
    });
});

// Shows the product's image and name above the form
async function showProduct(productId) {
    const icon = document.getElementById("productIcon");
    const title = document.getElementById("pageTitle");

    // default state: no product chosen yet, or the lookup failed
    title.textContent = "Write a review";
    icon.textContent = "🍶";
    if (!productId) return;

    try {
        const data = await api(`/api/product/retrieve/${productId}`, "GET");
        if (!data.success) return;

        title.textContent = `Write a review for ${data.product.name}`;

        if (data.product.imageUrl) {
            const img = document.createElement("img");
            img.src = data.product.imageUrl;
            img.alt = data.product.name;
            img.onerror = () => {
                icon.textContent = "🍶";
            }; // broken link, keep the placeholder
            icon.replaceChildren(img);
        }
    } catch (err) {
        // leave the default title and icon
    }
}

// All validation (rating range, completed order, duplicate review) happens in the
// create_review database function. This only sends the form and shows the result.
async function createReview(e) {
    e.preventDefault();
    const button = e.target.querySelector("button[type='submit']");
    button.disabled = true;

    try {
        const data = await api("/api/review/create", "POST", {
            productId: document.getElementById("productId").value,
            rating: document.getElementById("rating").value,
            reviewText: document.getElementById("reviewText").value,
        });

        if (data.success) {
            showMessage(data.message + " Redirecting to your reviews...", "success");
            localStorage.removeItem("selectedProductId");
            localStorage.removeItem("selectedProductName");
            setTimeout(() => {
                window.location.href = "/review/retrieve/all";
            }, 1200);
            return; // leave the button disabled while redirecting
        }
        showMessage(data.message, "error"); // message comes from the database function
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

// Sends an authenticated JSON request and returns the parsed response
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
        // expired or invalid token
        localStorage.clear();
        window.location.href = "/auth/login";
        throw new Error("Session expired. Please log in again.");
    }

    const text = await res.text();
    try {
        return JSON.parse(text);
    } catch {
        // an HTML page came back (for example a 404), which means the route isn't reachable
        throw new Error(`Server returned ${res.status} instead of JSON.`);
    }
}
