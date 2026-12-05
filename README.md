# Cài đặt gộp AikoPanel v3 (Web mới) + AikoPanel v1 (Web cũ) trên 1 VPS

Repo này gộp chung việc cài đặt backend cho **2 website khác phiên bản (v3 + v1)** trên cùng 1 VPS mà **không bị ghi đè cấu hình hay xung đột service**.

## 1. Kiến trúc 2 service tách biệt

| Thành phần | Web mới (AikoPanel v3 - DVS Team) | Web cũ (AikoPanel v1) |
|---|---|---|
| Phiên bản core | `AikoServer v3.x` | `Aiko-Server v1.9.1` |
| Thư mục binary | `/usr/local/Aiko-Server/` | `/usr/local/Aiko-Server-v1/` |
| File cấu hình | `/etc/Aiko-Server/aiko.yml` | `/etc/Aiko-Server-v1/aiko.yml` |
| Systemd service | `Aiko-Server.service` | `Aiko-Server-v1.service` |
| Lệnh quản lý | `aiko-server` (hoặc `Aiko-Server`) | `aiko-server-v1` |

---

## 2. Đưa repo lên GitHub của bạn

Tạo một repository mới trên GitHub (ví dụ `AikoPanel-V1-V3-Merged`) và đẩy toàn bộ 3 file trong thư mục này lên nhánh `main`:
- `install.sh`
- `aiko-server-v1.sh`
- `README.md`

```bash
git init
git add .
git commit -m "Merge AikoPanel v3 and v1 installer"
git branch -M main
git remote add origin https://github.com/<USER_GITHUB_CUA_BAN>/<TEN_REPO>.git
git push -u origin main
```

---

## 3. Lệnh cài đặt 1 dòng trên VPS

Đăng nhập quyền root (`sudo -i`) rồi chạy lệnh sau (thay `<USER_GITHUB_CUA_BAN>/<TEN_REPO>` và các thông tin Web của bạn):

### Cách A: Truyền sẵn thông tin qua biến môi trường + chạy cài gộp luôn (`all`)
```bash
export DVSapiHost="domain-web-moi.com" \
       DVSapiKey="API_KEY_WEB_MOI" \
       V1_API_HOST="https://domain-web-cu.com" \
       V1_API_KEY="API_KEY_WEB_CU" && \
bash <(curl -Ls https://raw.githubusercontent.com/<USER_GITHUB_CUA_BAN>/<TEN_REPO>/main/install.sh) all
```

### Cách B: Mở menu chọn tương tác
```bash
bash <(curl -Ls https://raw.githubusercontent.com/<USER_GITHUB_CUA_BAN>/<TEN_REPO>/main/install.sh)
```
Menu hỗ trợ:
1. **Cài gộp cả 2 (Web mới v3 + Web cũ v1)**
2. **Chỉ cài Web mới (AikoPanel v3 - DVS Team)**
3. **Chỉ cài Web cũ (AikoPanel v1 - tách riêng service)**
4. **Cấu hình lại Node cho Web cũ (v1)**
5. **Kiểm tra trạng thái & Port cả 2 service**
6. **Gỡ cài đặt Web cũ (v1)** (không ảnh hưởng Web mới v3)

---

## 4. Cách cấu hình Port để không bị trùng trên 1 VPS

Vì cả 2 backend cùng chạy trên 1 VPS nên **không được mở trùng cổng** giữa 2 web:

- **Trên Web mới (v3):** Tạo Node chạy cổng **443** (VD: Trojan/VLESS/VMess TLS port `443`).
- **Trên Web cũ (v1):** Tạo Node chạy cổng **80** (hoặc `8080`, `2052`, `2082` nếu dùng Cloudflare) và khi script hỏi `CertMode` cho Node v1 thì giữ mặc định **`none`**.

> Nếu bạn bật cả Web mới lẫn Web cũ cùng lắng nghe trực tiếp port `443` (hoặc cùng port `80`) trên cùng 1 VPS, service chạy sau sẽ báo lỗi `address already in use` và không khởi động được.

---

## 5. Các lệnh quản lý sau khi cài

### Quản lý Web mới (v3)
```bash
aiko-server          # Mở menu quản lý Web mới v3
aiko-server status   # Kiểm tra trạng thái v3
aiko-server log      # Xem log realtime v3
aiko-server restart  # Khởi động lại v3
```

### Quản lý Web cũ (v1)
```bash
aiko-server-v1          # Mở menu quản lý Web cũ v1
aiko-server-v1 status   # Kiểm tra trạng thái v1
aiko-server-v1 log      # Xem log realtime v1
aiko-server-v1 config   # Sửa /etc/Aiko-Server-v1/aiko.yml và tự restart
aiko-server-v1 cert     # Cấp chứng chỉ SSL riêng vào /etc/Aiko-Server-v1/cert/
aiko-server-v1 restart  # Khởi động lại v1
```

### Kiểm tra nhanh cả 2 service và port đang mở
```bash
systemctl status Aiko-Server Aiko-Server-v1 --no-pager
ss -tulpn | grep Aiko-Server
```

---

## 6. Lưu ý bảo mật

- **Không bao giờ ghi thẳng `DVSapiKey`, `V1_API_KEY`, hoặc `CLOUDFLARE_API_KEY` vào file trong repo public.** Luôn truyền qua biến môi trường `export ...` khi chạy lệnh trên VPS.
- Nếu trước đây bạn từng để lộ API Key của Panel hoặc Global API Key của Cloudflare trong các repo public cũ (`xrayr2lands.sh`, v.v.), hãy **đổi ngay các key đó** trong trang quản trị Panel và Cloudflare.
