# ST0525 Database Systems CA1: HydroMax Shop

Online shopping web application (Node.js, Express and PostgreSQL) extended with a review feature, a nested comment feature and an admin sales dashboard. The business rules and validation live in PostgreSQL functions. The Node.js code only calls them and displays their messages.

**Student:** Joseph Wei Jun Rucerito
**Student No.:** P2523426
**Class:** DIT/FT/2A/21
**Module:** ST0525 Database Systems, AY2026/2027 Semester 2

---

## Prerequisites

- Node.js (v18 or later) and npm
- PostgreSQL (with pgAdmin)
- The `ecommerce_restore.sql` file from BrightSpace

## 1. Database setup

1. In pgAdmin, create a database named `ecommerce`.
2. Restore `ecommerce_restore.sql` into it (BrightSpace > Resources > Guides > "How to restore from a backup file"). This creates and seeds the 5 original tables.
3. Open the Query Tool on the `ecommerce` database and run these files **in this order**. They are in the project folder, next to `app.js`:

| Order | File | What it does |
|---|---|---|
| 1 | `review_comment_schema.sql` | Creates the `review` and `comment` tables with their constraints and indexes |
| 2 | `review_functions.sql` | `create_review`, `update_review`, `delete_review`, `get_reviews` |
| 3 | `comment_functions.sql` | `create_comment`, `get_comments`, `delete_comment` |
| 4 | `summary_functions.sql` | `get_sale_order_summary` |

The schema file is meant to be run once on a fresh database. The function files use `CREATE OR REPLACE`, so they are safe to run again.

`functions_&_stored_procedures.sql` is an export of all the functions from the final database, for reference.

## 2. Application setup

1. Create a `.env` file in the project folder (next to `package.json`):

```
PORT=3000
DB_HOST=localhost
DB_PORT=5432
DB_USER=postgres
DB_PASSWORD=<your PostgreSQL password>
DB_NAME=ecommerce
JWT_SECRET=<any long random text>
JWT_EXPIRES_IN=24h
```

`JWT_SECRET` and `JWT_EXPIRES_IN` are required. Without them, login fails with "Server error".

2. Install the dependencies:
```
npm install
```
3. Start the app:
```
npm run dev
```
4. You should see `Server running on http://localhost:3000` in the console. Open http://localhost:3000/auth/login.

## Demo accounts (password for all: `Password1!`)

| Username | Role | Use it for |
|---|---|---|
| `admin` | Admin | Sales dashboard |
| `johnsmith` | User | Writing reviews, comments |
| `janetaylor` | User | Commenting on another member's review |
| `mikewong` | User | Has a PACKING order (product 4) |
| `davidtan` | User | Has a CANCELLED order (product 9) |

## Features

### Reviews
- **Create:** click **Write a Review** on a product card (`/review/create/`).
- **My reviews:** `/review/retrieve/all/` lists your reviews, with **Update** and **Delete** buttons.
- **Update / Delete:** `/review/update/` and `/review/delete/`.
- A review can only be created for a product the member ordered in a `COMPLETED` order, with one review per member per product. Members can only update or delete their own reviews. Deleting a review deletes its comments.

### Comments
- Click **View Reviews** on a product card (`/product/retrieve?id=<product id>`) to see the product, its reviews and their comments.
- Comments can be nested, so a comment can reply to another comment.
- The review's author cannot add a top-level comment on their own review, but can reply to other members' comments.
- A member can only delete their own comments. Deleting a comment also deletes its replies.

### Admin dashboard
- Log in as `admin` to open `/admin/dashboard/salesOrderSummary/`.
- Filters: start and end date, product category, gender, order status, age group.
- Sort by order date, total amount, customer name, status or number of orders.
- Group by product, category, gender, age group or customer.
- **Export CSV** downloads whatever the table is showing.
- The seed orders are from 2025. Try the dates `01/01/2025` to `10/01/2025` (expected: 4 records, 2 orders, S$156.30, 2 customers, S$78.15), or leave the dates empty to include every order.

## Database design

| Table | Purpose |
|---|---|
| `review` | `member_id` and `product_id` (foreign keys), `rating` (1 to 5), `review_text`, `created_at`, `updated_at`. `UNIQUE (member_id, product_id)`. |
| `comment` | `review_id` and `member_id` (foreign keys), `parent_comment_id` (self-reference, NULL for a top-level comment), `comment_text`, `created_at`. |

- The composite foreign key `(parent_comment_id, review_id)` makes sure a reply belongs to the same review as its parent.
- Both the review and the comment foreign keys use `ON DELETE CASCADE`, so removing a review or a comment also removes what hangs under it.
- The 5 original tables are unchanged.

### Database functions

| Function | Rules it enforces |
|---|---|
| `create_review` | Member and product exist; rating 1 to 5; text not empty; member has a COMPLETED order for the product; one review per product. Gives specific messages for PACKING, CANCELLED and never-purchased products. |
| `update_review` | Only the author can update; rating and/or text; refreshes `updated_at`. |
| `delete_review` | Only the author can delete; comments removed by cascade. |
| `get_reviews` | The member's reviews with the product name, newest first. |
| `create_comment` | Member and review exist; text not empty and up to 1000 characters; the review's author cannot add a top-level comment; a reply must belong to the same review as its parent. |
| `get_comments` | The review's comments as a tree in display order with a `depth` column (recursive query). |
| `delete_comment` | Only the author can delete; returns how many comments were removed (the comment plus its replies). |
| `get_sale_order_summary` | Joins `member`, `sale_order`, `sale_order_item` and `product`; optional filters; sorting; grouping with `count`, `sum`. All parameters are optional and can be combined. |

Errors from these functions are shown as they are in the application.

## Assumptions

- A member reviews a product once (they can edit it later), even if they ordered it several times.
- Any member except the review's author can comment on a review. The author can reply to comments.
- Comments cannot be edited, as the brief says (create, retrieve and delete only).
- Age groups in the dashboard are calculated from `dob`: Under 20, 20-29, 30-39, 40 and above.
- Stat cards on the dashboard reflect the filtered line items, so filter by `COMPLETED` for true revenue.

## Project structure (added or changed files)

```
models/        reviewModel.js, commentModel.js, adminModel.js
controllers/   reviewController.js, commentController.js, adminController.js
routes/        reviews.js, comments.js, admin.js
public/review/ create, retrieve/all, update, delete pages (+ shared style.css)
public/product/retrieve/            product list and single-product page with reviews and comments
public/admin/dashboard/salesOrderSummary/   admin dashboard
config/database.js                  fix so Date values are not broken by the camelCase conversion
*.sql                               schema and database functions (see Database setup)
```