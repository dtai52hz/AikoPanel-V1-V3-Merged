# Cài đặt gộp AikoPanel v3 (Web mới) + AikoPanel v1 (Web cũ) trên 1 VPS

Repo này đã kéo sẵn mã nguồn/nhị phân từ cả 2 repo (`dvsteam/Server-AikoPanel` và `Dilysm/AikoR_texpn`), tích hợp thành **1 repo duy nhất** để chạy song song **Web mới v3** + **Web cũ v1** trên cùng 1 VPS mà không bị ghi đè cấu hình hay xung đột service.

## 1. Cấu trúc thư mục repo

```text
AikoPanel-V1-V3-Merged/
├── install.sh                 # Script cài đặt gộp (chạy được cả offline từ git clone lẫn curl 1 dòng)
├── README.md                  # Hướng dẫn sử dụng
├── v3/                        # Mã nguồn kéo từ dvsteam/Server-AikoPanel (Web mới v3)
│   ├── dvsteam.zip
│   ├── AikoServer-install.sh
│   └── Aiko-Server.sh
└── v1/                        # Mã nguồn refactor từ Dilysm/AikoR_texpn (Web cũ v1, tách riêng service)
    ├── xrayr2lands-v1.sh      # Script cài nhanh kiểu xrayr2lands cho v1 (đã sửa lỗi & bỏ key cứng)
    └── aiko-server-v1.sh      # CLI quản lý riêng cho service Aiko-Server-v1
```

## 2. Kiến trúc 2 service tách biệt trên VPS

| Thành phần | Web mới (AikoPanel v3 - DVS Team) | Web cũ (AikoPanel v1) |
|---|---|---|
| Phiên bản core | `AikoServer v3.x` | `Aiko-Server` bản mới nhất (fallback `v1.9.1`) |
| Thư mục binary | `/usr/local/Aiko-Server/` | `/usr/local/Aiko-Server-v1/` |
| File cấu hình | `/etc/Aiko-Server/aiko.yml` | `/etc/Aiko-Server-v1/aiko.yml` |
| Chứng chỉ SSL | Theo cấu hình mặc định của v3 | `/etc/Aiko-Server-v1/cert/` |
| Systemd service | `Aiko-Server.service` | `Aiko-Server-v1.service` |
| Lệnh quản lý | `aiko-server` (hoặc `Aiko-Server`) | `aiko-server-v1` |

---

## 3. Cài đặt trên VPS (chọn 1 trong 2 cách)

Đăng nhập quyền `root` (`sudo -i`) trước khi chạy.

### Cách 1: Chạy 1 dòng qua `curl` (lấy `v3/dvsteam.zip` trực tiếp từ chính repo này qua `REPO_RAW_BASE`)

```bash
export REPO_RAW_BASE="https://raw.githubusercontent.com/dtai52hz/AikoPanel-V1-V3-Merged/main" \
       DVSapiHost="domain-web-moi.com" \
       DVSapiKey="API_KEY_WEB_MOI" \
       V1_API_HOST="https://domain-web-cu.com" \
       V1_API_KEY="API_KEY_WEB_CU" && \
bash <(curl -Ls https://raw.githubusercontent.com/dtai52hz/AikoPanel-V1-V3-Merged/main/install.sh) all
```
*(Nếu không truyền `REPO_RAW_BASE`, script vẫn tự fallback tải `dvsteam.zip` từ repo gốc `dvsteam/Server-AikoPanel`. Bỏ chữ `all` để mở menu chọn tương tác, hoặc dùng `v3` / `v1` / `config-v1` / `status` / `uninstall-v1`.)*

### Cách 2: `git clone` về VPS (100% dùng file `v3/dvsteam.zip` & `v1/aiko-server-v1.sh` đã kéo sẵn trong repo)

```bash
git clone https://github.com/dtai52hz/AikoPanel-V1-V3-Merged.git
cd AikoPanel-V1-V3-Merged
export DVSapiHost="domain-web-moi.com" \
       DVSapiKey="API_KEY_WEB_MOI" \
       V1_API_HOST="https://domain-web-cu.com" \
       V1_API_KEY="API_KEY_WEB_CU"
bash install.sh all
```
*(Bỏ chữ `all` nếu muốn mở menu chọn từng bước, hoặc dùng `bash v1/xrayr2lands-v1.sh` nếu chỉ muốn cài riêng phần v1 kiểu `xrayr2lands`.)*

---

## 4. Cách cấu hình Port để không bị trùng trên 1 VPS

Vì cả 2 backend cùng chạy trên 1 VPS nên **không được mở trùng cổng** giữa 2 web:

- **Trên Web mới (v3):** Tạo Node chạy cổng **`443`** (VD: Trojan/VLESS/VMess TLS port `443`).
- **Trên Web cũ (v1):** Tạo Node chạy cổng **`80`** (hoặc `8080`, `2052`, `2082` nếu dùng Cloudflare) và khi script hỏi `CertMode` cho Node v1 thì giữ mặc định **`none`**.

> Nếu cả 2 web cùng mở trực tiếp port `443` (hoặc cùng port `80`) trên cùng 1 VPS, service chạy sau sẽ báo lỗi `address already in use`.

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
aiko-server-v1            # Mở menu quản lý Web cũ v1
aiko-server-v1 status     # Kiểm tra trạng thái v1
aiko-server-v1 log        # Xem log realtime v1
aiko-server-v1 config     # Sửa /etc/Aiko-Server-v1/aiko.yml và tự restart
aiko-server-v1 cert       # Cấp chứng chỉ SSL riêng vào /etc/Aiko-Server-v1/cert/
aiko-server-v1 restart    # Khởi động lại v1
aiko-server-v1 uninstall  # Gỡ riêng Web cũ v1 (không ảnh hưởng Web mới v3)
```

### Kiểm tra nhanh cả 2 service và port đang mở
```bash
systemctl status Aiko-Server Aiko-Server-v1 --no-pager
ss -tulpn | grep Aiko-Server
```

---

## 6. Lưu ý bảo mật

- **Không bao giờ ghi thẳng `DVSapiKey`, `V1_API_KEY`, hoặc `CLOUDFLARE_API_KEY` (`CF_API_KEY`) vào file trong repo public.** Luôn truyền qua biến môi trường `export ...` khi chạy lệnh trên VPS.
- Nếu trước đây bạn từng để lộ API Key của Panel hoặc Global API Key của Cloudflare trong các repo public cũ, hãy **đổi ngay các key đó** trong trang quản trị Panel và Cloudflare.
