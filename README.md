# QL Chi Tiêu Nhóm – Mua chung & quản lý chi tiêu nhóm

Ứng dụng giúp một nhóm (phòng trọ, CLB, lớp học) **đặt mua đồ dùng chung** và **theo dõi chi tiêu của cả nhóm**:
ai đã chi bao nhiêu, mỗi người cần đóng thêm/được nhận lại bao nhiêu, chi theo danh mục nào, còn bao nhiêu ngân sách.

| Thành phần | Công nghệ |
|---|---|
| App | Flutter (Android + Web), Provider |
| Backend | ASP.NET Core Web API (.NET 10), JWT, Entity Framework Core |
| CSDL server | **SQL Server** (`QLChiTieuNhomDB`), xem bằng SQL Server Management Studio |
| CSDL trên máy | **SQLite** (`sqflite`; trên Web dùng `sqflite_common_ffi_web`): lịch sử tìm kiếm, sản phẩm đã xem, cache xem offline |
| Đăng nhập Google / Facebook | Firebase Auth (chỉ để lấy token, dữ liệu vẫn lưu ở SQL Server) |

---

## 1. Cách chạy

### Bước 1 – Bật backend (API + SQL Server)
Nháy đúp file **`backend/chay_backend.bat`**, hoặc:
```bash
cd backend/QLChiTieuNhom.Api
dotnet run
```
- Server chạy ở `http://localhost:5080`.
- **Lần đầu chạy sẽ tự tạo database `QLChiTieuNhomDB` + dữ liệu mẫu** (tài khoản, 6 danh mục, 30 sản phẩm, 1 nhóm, vài đơn hàng).
- Mở SSMS → kết nối `.\THIENTAN` → thấy database `QLChiTieuNhomDB`.

> Nếu máy khác tên instance SQL Server, sửa `ConnectionStrings:Default` trong
> `backend/QLChiTieuNhom.Api/appsettings.json` (VD: `Server=.\\SQLEXPRESS;...` hoặc `Server=localhost;...`).

### Bước 2 – Chạy app
```bash
flutter run            # chọn Chrome hoặc máy ảo Android
```
| Thiết bị | Địa chỉ API app tự dùng |
|---|---|
| Chrome / Web | `http://localhost:5080` |
| Máy ảo Android | `http://10.0.2.2:5080` |
| Điện thoại thật (cùng Wi-Fi) | `flutter run --dart-define=API_URL=http://IP_MAY_TINH:5080` |

### Chia sẻ cho người khác bằng một link (máy này làm server)
Nháy đúp **`chia_se_web.bat`** ở thư mục gốc. File này dựng bản web, chép vào `backend/QLChiTieuNhom.Api/wwwroot`,
mở backend ở cửa sổ riêng rồi chạy `ngrok http 5080`. Gửi cho người khác link ở dòng `Forwarding https://...`.
- Phải tắt backend đang chạy trước. Máy này phải bật, giữ cả hai cửa sổ thì link mới dùng được.
- Bản ngrok miễn phí hiện một trang cảnh báo trước khi vào app, người dùng bấm **Visit Site**.
- Đăng nhập Google qua link: thêm tên miền ngrok vào Firebase Console → Authentication → Settings → Authorized domains.
- Ai có link cũng vào được: nên đổi mật khẩu tài khoản admin demo trước khi gửi link.
- **Sửa code xong:** vào link bằng tài khoản Admin → trang Tổng quan → nút **Cập nhật** (biểu tượng tải xuống trên thanh tiêu đề).
  - "Chỉ sửa app": server chạy `flutter build web`, chép vào `wwwroot`, trang tự tải lại. Link không bị ngắt.
  - "Có sửa backend": server thử biên dịch backend, dựng lại bản web rồi tự khởi động lại (link ngắt khoảng 1 phút).
    Nếu backend biên dịch lỗi thì không khởi động lại, xem lỗi ở "Xem nhật ký".
  - Thêm bảng hoặc cột mới trong CSDL thì nút này không tự tạo được, phải sửa SQL Server riêng.

### Thông báo "AppInspector: Error calling Runtime.evaluate ... Cannot find context with specified id"
Đây không phải lỗi của app. Khi chạy `flutter run -d chrome`, công cụ gỡ lỗi của Flutter giữ kết nối với tab Chrome.
Tải lại (F5) hoặc đóng tab đó thì công cụ báo dòng này, app vẫn chạy bình thường. Cách tránh:
- Muốn tải lại thì bấm phím `r` (hot reload) hoặc `R` (hot restart) trong cửa sổ đang chạy `flutter run`, không bấm F5 trên Chrome.
- Hoặc chạy không gắn công cụ gỡ lỗi: `flutter run -d web-server --web-port 8080` rồi mở http://localhost:8080.
- Hoặc chạy bản release: `flutter run -d chrome --release`.

### Tài khoản demo
| Role | Email | Mật khẩu |
|---|---|---|
| **Admin** | admin@qlchitieu.com | Admin@123 |
| **Member** | member@qlchitieu.com | Member@123 |
| Member | lan@qlchitieu.com / minh@qlchitieu.com | Member@123 |

Ở màn hình đăng nhập có nút **"Admin" / "Member"** để điền nhanh.

---

## 2. Cấu trúc code (phân theo role)

```
lib/
├── main.dart                      Khởi động app, Provider
├── core/                          Dùng chung toàn app
│   ├── config/api_config.dart     Địa chỉ backend
│   ├── network/api_client.dart    Gọi HTTP, gắn JWT, xử lý lỗi
│   ├── theme/                     Màu sắc (app_colors) + giao diện (app_theme)
│   └── utils/                     Định dạng tiền/ngày, kiểm tra form
├── data/
│   ├── local/local_db.dart        ⭐ SQLite trên máy: search_history, recent_products, api_cache
│   ├── models/models.dart         Các model: User, Category, Product, Cart, Order, Group...
│   └── services/                  Gọi API theo nhóm chức năng
│       ├── auth_service.dart        (chung) đăng nhập, đăng ký, OTP, Google
│       ├── catalog_service.dart     (chung) danh mục + sản phẩm
│       ├── order_service.dart       (member) giỏ hàng, đặt hàng, thanh toán
│       ├── group_service.dart       (member) nhóm chi tiêu
│       └── admin_service.dart       (admin) người dùng, đơn hàng, thống kê
├── providers/                     auth_provider (phiên đăng nhập), cart_provider (giỏ hàng)
├── widgets/                       Widget dùng chung: ảnh, phân trang, thẻ sản phẩm...
└── screens/
    ├── auth/                      ĐĂNG NHẬP / ĐĂNG KÝ (chưa đăng nhập)
    │   └── auth_gate.dart         ⭐ Điều hướng theo role: Admin → AdminShell, Member → MemberShell
    ├── admin/                     ⭐ CHỈ ADMIN
    │   ├── admin_shell.dart
    │   ├── dashboard/  categories/  products/  orders/  users/
    ├── member/                    ⭐ CHỈ MEMBER
    │   ├── member_shell.dart
    │   ├── home/  catalog/  cart/  orders/  groups/
    └── shared/                    Dùng cho cả 2 role: tài khoản, đổi mật khẩu, chi tiết đơn

backend/QLChiTieuNhom.Api/
├── Program.cs                     Cấu hình JWT, CORS, SQL Server, ảnh tĩnh
├── Models/                        Bảng SQL (User, Category, Product, CartItem, Order, OrderItem, Group...)
├── Data/AppDbContext.cs           Cấu hình bảng, khóa ngoại
├── Data/DbSeeder.cs               Dữ liệu mẫu + tài khoản demo
├── Dtos/                          Dữ liệu vào/ra API
├── Services/                      JWT, gửi email OTP, lưu ảnh, QR thanh toán, xác thực Google
└── Controllers/
    ├── AuthController.cs          (chung)  /api/auth/...
    ├── CategoriesController.cs    GET: mọi người · POST/PUT/DELETE: [Admin]
    ├── ProductsController.cs      GET: mọi người · POST/PUT/DELETE: [Admin]
    ├── CartController.cs          [Member] /api/cart
    ├── OrdersController.cs        [Member] /api/orders
    ├── GroupsController.cs        [Member] /api/groups
    ├── AdminUsersController.cs    [Admin]  /api/admin/users
    ├── AdminOrdersController.cs   [Admin]  /api/admin/orders
    └── AdminStatsController.cs    [Admin]  /api/admin/stats

database/QLChiTieuNhomDB.sql       Script tạo bảng (để xem / đưa vào báo cáo)
```

---

## 3. Đối chiếu yêu cầu của đề → file code

Tất cả chức năng đều **gọi qua REST API** (backend ASP.NET Core) và lưu ở **SQL Server**.

### Nhóm xác thực người dùng
| Chức năng | App (Flutter) | API |
|---|---|---|
| Đăng ký | `screens/auth/register_screen.dart` | `POST /api/auth/register` |
| Đăng nhập | `screens/auth/login_screen.dart` | `POST /api/auth/login` |
| Đổi mật khẩu | `screens/shared/change_password_screen.dart` | `POST /api/auth/change-password` |
| Quản lý member | `screens/admin/users/user_list_screen.dart` (thêm, khóa/mở khóa, xóa) | `/api/admin/users` |
| Quản lý role người dùng | `user_list_screen.dart` → "Đổi role" | `PUT /api/admin/users/{id}/role` |
| Đăng xuất | `screens/shared/profile_screen.dart` | xóa JWT |
| Phân quyền Member / Admin | `screens/auth/auth_gate.dart` + `[Authorize(Roles = "Admin")]` + `Common/CurrentUserMiddleware.cs` | |
| ➕ Xác thực email (OTP) | `screens/auth/verify_email_screen.dart` | `POST /api/auth/verify-email` |
| ➕ Quên mật khẩu (OTP) | `screens/auth/forgot_password_screen.dart` | `/api/auth/forgot-password`, `/reset-password` |
| ➕ Đăng nhập Google | `login_screen.dart` + `data/services/auth_service.dart` | `POST /api/auth/google` |
| ➕ Đăng nhập Facebook | `login_screen.dart` + `data/services/auth_service.dart` | `POST /api/auth/facebook` |

### Quản lý danh mục (admin)
| Chức năng | App | API |
|---|---|---|
| Hiển thị / Thêm / Sửa / Xóa | `screens/admin/categories/` | `/api/categories` |
| Kiểm tra danh mục còn sản phẩm trước khi xóa | `category_list_screen.dart` + `CategoriesController.Delete` | trả 409 nếu còn sản phẩm |
| ➕ Upload ảnh (thêm, sửa, xóa) | `category_form_screen.dart` + `widgets/image_picker_field.dart` | `Services/FileStorageService.cs` |

### Quản lý sản phẩm theo danh mục (admin) – có upload file và phân trang
| Chức năng | App | API |
|---|---|---|
| Hiển thị có phân trang, lọc theo danh mục | `screens/admin/products/product_list_screen.dart` | `GET /api/products?categoryId=&page=` |
| Thêm (bắt buộc ảnh) | `product_form_screen.dart` | `POST /api/products` |
| Xóa (xóa ảnh kèm theo) | `product_list_screen.dart` | `DELETE /api/products/{id}` |
| Sửa (ảnh mới → xóa ảnh cũ) | `product_form_screen.dart` | `PUT /api/products/{id}` |
| ➕ Kiểm tra sản phẩm có trong đơn hàng trước khi xóa | | `ProductsController.Delete` trả 409 |

### Hiển thị sản phẩm trên trang chủ
| Chức năng | App |
|---|---|
| Danh mục sản phẩm | `screens/member/home/home_screen.dart` |
| Sản phẩm mới nhất có phân trang | `home_screen.dart` (`widgets/pagination_bar.dart`) |
| Sản phẩm theo danh mục + phân trang | `screens/member/catalog/category_products_screen.dart` |
| Tìm kiếm + phân trang (tìm không dấu: "ca phe" → "Cà phê") | `screens/member/catalog/search_screen.dart` |
| Chi tiết sản phẩm | `screens/member/catalog/product_detail_screen.dart` |
| ➕ Sản phẩm liên quan + phân trang | `product_detail_screen.dart` → `GET /api/products/{id}/related` |

### Quản lý giỏ hàng
| Chức năng | App |
|---|---|
| Nút thêm giỏ hàng + thêm vào giỏ | `widgets/product_card.dart`, `screens/member/cart/cart_actions.dart` |
| Số lượng trên icon giỏ hàng | `widgets/common.dart` → `CartIconButton`, `member_shell.dart` |
| Hiển thị / cập nhật số lượng / xóa | `screens/member/cart/cart_screen.dart` |
| Đặt hàng (checkout) | `screens/member/cart/checkout_screen.dart` |
| Chi tiết đơn hàng | `screens/shared/order_detail_screen.dart` |
| ➕ Tìm kiếm đơn hàng | `screens/member/orders/my_orders_screen.dart` |
| ➕ Thanh toán VietQR, VNPay | `screens/member/cart/payment_screen.dart` + `Services/PaymentQrService.cs` |

### Quản lý đơn hàng (admin)
| Chức năng | App |
|---|---|
| Danh sách đơn hàng | `screens/admin/orders/admin_order_list_screen.dart` |
| Cập nhật trạng thái | `screens/shared/order_detail_screen.dart` (isAdmin) |
| ➕ Tìm kiếm đơn hàng | `admin_order_list_screen.dart` |
| ➕ Lọc theo ngày | `admin_order_list_screen.dart` → "Lọc ngày" |

### SQLite (lưu trên máy người dùng)
`lib/data/local/local_db.dart` – 3 bảng, xóa sạch khi đăng xuất:
| Bảng | Dùng ở đâu |
|---|---|
| `search_history` | `screens/member/catalog/search_screen.dart` – "Tìm kiếm gần đây" (xóa từng mục / xóa tất cả) |
| `recent_products` | `product_detail_screen.dart` ghi, `home_screen.dart` hiện mục "Đã xem gần đây" |
| `api_cache` | `data/services/catalog_service.dart` – lưu danh mục + sản phẩm; mất mạng vẫn xem được trang chủ |

Test: `test/local_db_test.dart` (chạy SQLite thật).

### Phần riêng của đề tài: chi tiêu nhóm
`screens/member/groups/` – tạo nhóm, tham gia bằng mã mời, khi đặt hàng chọn "Tính vào chi tiêu nhóm";
xem tổng chi theo tháng, so với ngân sách, biểu đồ theo danh mục, ai cần đóng thêm / được nhận lại.

---

## 4. Cấu hình thêm (không bắt buộc)

Tất cả trong `backend/QLChiTieuNhom.Api/appsettings.json`:

- **Gửi email OTP thật** – chép `appsettings.Local.example.json` thành `appsettings.Local.json` (cùng thư mục) rồi điền
  Gmail và *mật khẩu ứng dụng* 16 ký tự (Google Account → Bảo mật → Xác minh 2 bước → Mật khẩu ứng dụng).
  Tệp này nằm trong `.gitignore` nên mật khẩu không lên GitHub. Lưu xong không cần bật lại server.
  Khi chưa điền, hệ thống chạy **chế độ demo**: mã OTP hiện ngay trên app và in ra cửa sổ server.
  Đã điền thì app không hiện mã nữa, người dùng phải mở email để lấy mã.
- **Số tài khoản nhận VietQR** – mục `Payment` (`BankBin` 970436 = Vietcombank, `AccountNo`, `AccountName`).
  Mã QR theo chuẩn NAPAS, app ngân hàng quét được. Nút **"Giả lập thanh toán thành công"** dùng khi demo.
- **Đăng nhập Google** – vào Firebase Console project `qlchitieunhom-d9d2d` → Authentication → Sign-in method → bật **Google**.
  Với Android, thêm SHA-1 (`cd android && gradlew signingReport`) vào Project settings.
- **Đăng nhập Facebook**:
  1. Vào https://developers.facebook.com → tạo App (loại *Consumer*) → thêm sản phẩm *Facebook Login*.
  2. Firebase Console → Authentication → Sign-in method → bật **Facebook**, dán *App ID* + *App Secret*.
  3. Copy *OAuth redirect URI* mà Firebase hiện ra (dạng `https://qlchitieunhom-d9d2d.firebaseapp.com/__/auth/handler`)
     → dán vào Facebook App → Facebook Login → Settings → *Valid OAuth Redirect URIs*.
  4. Khi App Facebook còn ở chế độ *Development*, chỉ tài khoản được thêm vào mục *Roles* của App mới đăng nhập được.
  5. Nếu một email đã đăng nhập bằng Google, Firebase sẽ báo email đã được dùng: hãy dùng nút Google cho email đó.

## 5. Lưu ý về đường dẫn thư mục
Thư mục hiện tại có dấu tiếng Việt (`đồ án`). Java/Gradle trên Windows **không build được Android** từ đường dẫn có dấu
(lỗi `Could not find or load main class org.gradle.wrapper.GradleWrapperMain`).
➡ Hãy đặt project ở đường dẫn **không dấu**, ví dụ `D:\duanfullter\do_an\qlchitieunhom`. Chạy Web (Chrome) thì không bị ảnh hưởng.
