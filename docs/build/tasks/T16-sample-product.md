# T16: App mẫu `invoice-app`

**Ưu tiên:** P0 · **Phụ thuộc:** T01 · **Đọc:** contract 07 (`.pdlc.yaml`)

## Mục tiêu
Đây là sản phẩm chạy thử đầu tiên, gồm một repo.

Có một sản phẩm nhỏ đang đối soát hóa đơn **bằng tay**, để hệ thống agent biến nó thành tự động.

## File
Repo riêng `invoice-app/`: `.pdlc.yaml`, `.gitignore` (có `.venv/`, `__pycache__/`, `.pytest_cache/`, `.ruff_cache/`, `*.db`), `pyproject.toml`, `uv.lock`, `README.md`, `src/invoice_app/{__init__,main,db,invoices,purchase_orders}.py`, `src/invoice_app/templates/*.html`, `tests/`

## Database (SQLite, đường dẫn từ biến `INVOICE_DB`)

| Bảng | Cột |
|---|---|
| `suppliers` | `tax_code` PK, `name` |
| `purchase_orders` | `po_no` PK, `supplier_tax_code`, `total_amount` INTEGER, `currency`, `status`, `delivery_type` |
| `invoices` | `id` PK, `invoice_no`, `supplier_tax_code`, `po_no` cho phép rỗng, `total_amount` INTEGER, `currency`, `kind`, `status`, `note` |

- `purchase_orders.status`: `Nháp`, `Đã duyệt`, `Đã đóng`, `Đã hủy`. `delivery_type`: `Một đợt`, `Nhiều đợt`.
- `invoices.kind`: `Gốc`, `Điều chỉnh`, `Thay thế`. `status`: `Chưa đối soát`, `Đã khớp`, `Chờ xử lý tay`.
- Tiền là số nguyên theo đơn vị nhỏ nhất của loại tiền, VND thì là đồng.
- **Không** đặt `UNIQUE(invoice_no, supplier_tax_code)`, vì hóa đơn trùng là tình huống có thật cần xử lý.

## Màn hình

| Đường dẫn | Nội dung |
|---|---|
| `GET /` | Chuyển tới `/invoices` |
| `GET /health` | `{"status": "ok"}` |
| `GET /invoices` | Bảng hóa đơn, lọc theo trạng thái |
| `GET /invoices/{id}` | Hóa đơn cạnh PO, và form đặt trạng thái **bằng tay** kèm ghi chú |
| `POST /invoices/{id}/status` | Lưu trạng thái, chuyển về trang hóa đơn |
| `GET /purchase-orders` | Bảng PO |

Phần tử cần thao tác có `data-testid`.

## AC
- **AC1.** Mọi lệnh trong `.pdlc.yaml` chạy được từ một bản clone mới, và exit code 0. → `test_commands` trong `pdlc/tests/test_sample_product.py`
- **AC2.** `init_db` trên file chưa tồn tại tạo đủ bảng, chạy lần hai không mất dữ liệu. → `test_init_db_idempotent`
- **AC3.** Đổi trạng thái bằng tay được lưu và hiện lại đúng. Trạng thái lạ trả 422. → `test_manual_status`
- **AC4.** Danh sách rỗng hiện thông báo, không phải bảng trống. → `test_empty_list`
- **AC5.** App không chứa logic tự so hóa đơn với PO, và không có chữ nào về ngưỡng 500 hay 1.000 đồng. → kiểm tra bằng `grep`
- **AC6.** Chạy được khi không có mạng, sau khi đã `install`. → `test_runs_offline`

## Kiểm tra
`git init -b main` trong `invoice-app/`, đây là repo riêng. Trong `invoice-app/`: chạy lần lượt các lệnh của `.pdlc.yaml`. Commit trên `main`.

## Không làm
Không làm trước tính năng đối soát tự động. Đó là việc của hệ thống agent.
