// Basic instructions are provided to guide students.
// Students are required to implement any additional code deem necessary
// for their app to work.
document.addEventListener("DOMContentLoaded", () => {
  const token = localStorage.getItem("token");
  const role = localStorage.getItem("role");

  // Redirect non-admins away
  if (!token || parseInt(role) !== 1) {
    window.location.href = "/auth/login";
    return;
  }

  const username = localStorage.getItem("username") || "Admin";
  document.getElementById("navUsername").textContent = username;

  // Set default date range: last 6 months to today
  const today = new Date();
  const sixMonthsAgo = new Date();
  sixMonthsAgo.setMonth(today.getMonth() - 6);

  document.getElementById("endDate").value = formatDate(today);
  document.getElementById("startDate").value = formatDate(sixMonthsAgo);
});

function formatDate(date) {
  return date.toISOString().split("T")[0];
}

// ---------- helpers ----------

const DETAIL_HEADERS = [
  "Order ID", "Order Date", "Customer Name", "Gender", "Product Name",
  "Category", "Qty", "Unit Price", "Total Amount", "Status",
];
const GROUP_LABELS = {
  product: "Product", category: "Category", gender: "Gender",
  age_group: "Age Group", customer: "Customer",
};

function escapeHtml(text) {
  const div = document.createElement("div");
  div.textContent = text ?? "";
  return div.innerHTML;
}
const money = (v) => `S$${parseFloat(v).toFixed(2)}`;
const shortDate = (v) =>
  new Date(v).toLocaleDateString("en-GB", { day: "2-digit", month: "short", year: "numeric" });
const genderName = (g) => (g === "M" ? "Male" : g === "F" ? "Female" : g || "");

function setHeaders(labels) {
  document.getElementById("summaryTableHead").innerHTML =
    `<tr>${labels.map((l) => `<th>${l}</th>`).join("")}</tr>`;
}

function showLoadingRow() {
  document.getElementById("summaryTableBody").innerHTML = Array(3).fill(
    `<tr class="loading-row"><td colspan="10"><div class="loading-cell"></div></td></tr>`
  ).join("");
}

// Reads the filter form. Rules (dates, valid options) are checked by the database function.
function buildParams(groupBy) {
  const params = new URLSearchParams();
  const add = (key, id) => {
    const value = document.getElementById(id).value;
    if (value) params.append(key, value);
  };
  add("startDate", "startDate");
  add("endDate", "endDate");
  add("productType", "productCategory");
  add("gender", "genderFilter");
  add("status", "statusFilter");
  add("ageGroup", "ageGroupFilter");
  add("sortBy", "sortBy");
  params.append("groupBy", groupBy);
  return params;
}

async function fetchSummary(groupBy) {
  const res = await fetch(`/api/admin/dashboard/salesOrderSummary?${buildParams(groupBy)}`, {
    headers: { Authorization: `Bearer ${localStorage.getItem("token")}` },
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

// ---------- load, render, stats, export ----------

async function loadSummary() {
  const msgEl = document.getElementById("message");
  msgEl.className = "message hidden";
  showLoadingRow();

  const groupBy = document.getElementById("groupBy").value;

  try {
    // The line items always feed the stat cards so they match the filters
    const detail = await fetchSummary("none");
    if (!detail.success) {
      clearTable();
      showMessage(msgEl, detail.message, "error");   // message comes from the database function
      return;
    }
    updateStatCards(detail.rows);

    if (groupBy === "none") {
      renderTable(detail.rows);
      return;
    }

    const grouped = await fetchSummary(groupBy);
    if (!grouped.success) {
      clearTable();
      showMessage(msgEl, grouped.message, "error");
      return;
    }
    renderGroupedTable(grouped.rows, groupBy);
  } catch (err) {
    clearTable();
    showMessage(msgEl, err.message, "error");
  }
}

function renderTable(rows) {
  setHeaders(DETAIL_HEADERS);
  const tbody = document.getElementById("summaryTableBody");
  document.getElementById("resultCount").textContent =
    `${rows.length} record${rows.length !== 1 ? "s" : ""} found`;

  if (rows.length === 0) {
    tbody.innerHTML = `
      <tr><td colspan="10" class="table-placeholder">
        <div class="placeholder-content"><p>No orders match these filters.</p></div>
      </td></tr>`;
    return;
  }

  tbody.innerHTML = rows.map((r) => `
    <tr>
      <td>#${r.orderId}</td>
      <td>${shortDate(r.orderDate)}</td>
      <td>${escapeHtml(r.customerName)}</td>
      <td>${genderName(r.gender)}</td>
      <td>${escapeHtml(r.productName)}</td>
      <td><span class="category-badge">${escapeHtml(r.category)}</span></td>
      <td>${Number(r.quantity)}</td>
      <td>${money(r.unitPrice)}</td>
      <td><strong>${money(r.totalAmount)}</strong></td>
      <td><span class="status-badge status-${r.status.toLowerCase()}">${r.status}</span></td>
    </tr>`).join("");
}

// One row per group: the database has already grouped, counted and summed
function renderGroupedTable(rows, groupBy) {
  setHeaders([GROUP_LABELS[groupBy], "Orders", "Total Qty", "Total Amount", "Avg Per Order"]);
  const tbody = document.getElementById("summaryTableBody");
  document.getElementById("resultCount").textContent =
    `${rows.length} group${rows.length !== 1 ? "s" : ""} found`;

  if (rows.length === 0) {
    tbody.innerHTML = `
      <tr><td colspan="10" class="table-placeholder">
        <div class="placeholder-content"><p>No orders match these filters.</p></div>
      </td></tr>`;
    return;
  }

  tbody.innerHTML = rows.map((r) => {
    const orders = Number(r.orderCount);
    const amount = parseFloat(r.totalAmount);
    const label = groupBy === "gender" ? genderName(r.groupLabel) : r.groupLabel;
    return `
      <tr>
        <td>${escapeHtml(label)}</td>
        <td>${orders}</td>
        <td>${Number(r.quantity)}</td>
        <td><strong>${money(amount)}</strong></td>
        <td>${money(amount / orders)}</td>
      </tr>`;
  }).join("");
}

function updateStatCards(rows) {
  const orders = new Set(rows.map((r) => r.orderId)).size;
  const customers = new Set(rows.map((r) => r.customerName)).size;
  const revenue = rows.reduce((sum, r) => sum + parseFloat(r.totalAmount), 0);

  document.getElementById("statTotalOrders").textContent = orders;
  document.getElementById("statTotalRevenue").textContent = money(revenue);
  document.getElementById("statTotalCustomers").textContent = customers;
  document.getElementById("statAvgOrder").textContent = orders ? money(revenue / orders) : money(0);
}

function clearTable() {
  const tbody = document.getElementById("summaryTableBody");
  const countEl = document.getElementById("resultCount");
  countEl.textContent = "No data loaded";
  tbody.innerHTML = `
    <tr>
      <td colspan="10" class="table-placeholder">
        <div class="placeholder-content">
          <div class="placeholder-icon">📊</div>
          <p>Use the filters above and click <strong>Search</strong> to load data.</p>
        </div>
      </td>
    </tr>`;

  // Reset stat cards
  ["statTotalOrders", "statTotalRevenue", "statTotalCustomers", "statAvgOrder"]
    .forEach((id) => {
      document.getElementById(id).textContent = "–";
    });
}

function resetFilters() {
  document.getElementById("startDate").value = "";
  document.getElementById("endDate").value = "";
  document.getElementById("productCategory").value = "";
  document.getElementById("sortBy").value = "order_date";
  document.getElementById("genderFilter").value = "";
  document.getElementById("statusFilter").value = "";
  document.getElementById("ageGroupFilter").value = "";
  document.getElementById("groupBy").value = "none";

  setHeaders(DETAIL_HEADERS);   // back to the line-item column headings after a grouped search
  clearTable();
  document.getElementById("message").className = "message hidden";
}

// Exports whatever the table is currently showing (line items or groups)
function exportCSV() {
  const table = document.getElementById("summaryTable");
  const bodyRows = [...table.querySelectorAll("tbody tr")].filter(
    (tr) => tr.querySelectorAll("td").length > 1
  );

  if (bodyRows.length === 0) {
    showMessage(document.getElementById("message"), "Nothing to export. Run a search first.", "error");
    return;
  }

  const cell = (text) => `"${text.trim().replace(/"/g, '""')}"`;
  const header = [...table.querySelectorAll("thead th")].map((th) => cell(th.textContent));
  const lines = bodyRows.map((tr) =>
    [...tr.querySelectorAll("td")].map((td) => cell(td.textContent)).join(",")
  );

  const csv = [header.join(","), ...lines].join("\r\n");
  const blob = new Blob(["\uFEFF" + csv], { type: "text/csv;charset=utf-8;" });
  const link = document.createElement("a");
  link.href = URL.createObjectURL(blob);
  link.download = "sales_order_summary.csv";
  link.click();
  URL.revokeObjectURL(link.href);
}

function showMessage(el, msg, type) {
  el.textContent = msg;
  el.className = `message ${type}`;
}

function logout() {
  localStorage.clear();
  window.location.href = "/auth/login";
}