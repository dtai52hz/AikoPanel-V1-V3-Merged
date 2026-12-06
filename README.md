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

| Thành phần | Web mới (AikoPanel v3) | Web cũ (AikoPanel v1) |
|---|---|---|
| Phiên bản core | `AikoServer v3.x` | `Aiko-Server` bản mới nhất (fallback `v1.9.1`) |
| Thư mục binary | `/usr/local/Aiko-Server/` | `/usr/local/Aiko-Server-v1/` |
| File cấu hình | `/etc/Aiko-Server/aiko.yml` | `/etc/Aiko-Server-v1/aiko.yml` |
| Chứng chỉ SSL | `/etc/Aiko-Server/cert/` | `/etc/Aiko-Server-v1/cert/` |
| Systemd service | `Aiko-Server.service` | `Aiko-Server-v1.service` |
| Lệnh quản lý | `aiko-server` (hoặc `Aiko-Server`) | `aiko-server-v1` |

---

## 3. Cài đặt trên VPS (tự điền Node ID, giao thức & chạy Cert luôn)

Đăng nhập quyền `root` (`sudo -i`) trước khi chạy.

### Cách 1: Chạy 1 dòng tự động 100% (điền sẵn Node ID + giao thức + tự cấp Cert)

Ví dụ cấu hình chuẩn: **Web mới v3 chạy port `443` (Trojan + tự tạo Cert)** và **Web cũ v1 chạy port `80` (VMess, không TLS)**:

#### Kiểu dùng tham số dòng lệnh (`--flag`) — gọn nhất (có sẵn tối ưu mạng + chặn quảng cáo):
```bash
bash <(curl -Ls https://raw.githubusercontent.com/dtai52hz/AikoPanel-V1-V3-Merged/main/install.sh) all \
  --repo-raw-base "https://raw.githubusercontent.com/dtai52hz/AikoPanel-V1-V3-Merged/main" \
  --optimize-net --adblock \
  --v3-host "webmoi.com" --v3-key "API_KEY_WEB_MOI" --v3-node 1 --v3-type trojan --v3-cert-mode file --v3-cert-domain "node1.webmoi.com" \
  --v1-host "https://webcu.com" --v1-key "API_KEY_WEB_CU" --v1-node 2 --v1-type vmess --v1-cert-mode none
```

#### Hoặc kiểu dùng biến môi trường (`export`):
```bash
export REPO_RAW_BASE="https://raw.githubusercontent.com/dtai52hz/AikoPanel-V1-V3-Merged/main" \
       OPTIMIZE_NET="1" \
       ENABLE_ADBLOCK="1" \
       DVSapiHost="webmoi.com" \
       DVSapiKey="API_KEY_WEB_MOI" \
       V3_NODE_ID="1" \
       V3_NODE_TYPE="trojan" \
       V3_CERT_MODE="file" \
       V3_CERT_DOMAIN="node1.webmoi.com" \
       V1_API_HOST="https://webcu.com" \
       V1_API_KEY="API_KEY_WEB_CU" \
       V1_NODE_ID="2" \
       V1_NODE_TYPE="vmess" \
       V1_CERT_MODE="none" && \
bash <(curl -Ls https://raw.githubusercontent.com/dtai52hz/AikoPanel-V1-V3-Merged/main/install.sh) all
```

> **Hỗ trợ nhiều Node cùng lúc:** Truyền cách nhau bằng dấu phẩy, ví dụ `--v3-node 1,2 --v3-type trojan,vmess` hoặc `--v1-node 10,11 --v1-type vmess,vless`.
> **Quản lý tốc độ & thiết bị linh hoạt theo Admin:** Để mặc định `0` (không truyền `--v1-speed-limit` / `--v1-device-limit`), mọi thay đổi tốc độ và số thiết bị trên trang Admin cả 2 web sẽ tự đồng bộ về node. Chỉ thêm `--v1-speed-limit 70` nếu muốn khóa cứng 1 trần chung cho v1.
> **Nếu không truyền `--v3-node` / `V3_NODE_ID`**, script sẽ chạy bộ cài tương tác `dvsteam` từ `v3/dvsteam.zip` (hoặc fallback từ `dvsteam/Server-AikoPanel`).

### Cách 2: `git clone` về VPS (100% dùng file `v3/` & `v1/` đã kéo sẵn trong repo)

```bash
git clone https://github.com/dtai52hz/AikoPanel-V1-V3-Merged.git
cd AikoPanel-V1-V3-Merged
bash install.sh all --optimize-net --adblock \
  --v3-host "webmoi.com" --v3-key "API_KEY_WEB_MOI" --v3-node 1 --v3-type trojan --v3-cert-mode file --v3-cert-domain "node1.webmoi.com" \
  --v1-host "https://webcu.com" --v1-key "API_KEY_WEB_CU" --v1-node 2 --v1-type vmess --v1-cert-mode none
```
*(Chạy `bash install.sh` không tham số để mở menu chọn từng bước, `bash install.sh optimize-net` để chỉ tối ưu mạng BBR+FQ, `bash install.sh adblock` để bật/cập nhật chặn quảng cáo cho VPS đã cài sẵn, hoặc `bash v1/xrayr2lands-v1.sh` nếu chỉ muốn cài riêng phần v1 kiểu `xrayr2lands`.)*

### Bật / Cập nhật chặn quảng cáo trên VPS đã cài sẵn (áp dụng cho cả v3 & v1)

```bash
bash <(curl -Ls https://raw.githubusercontent.com/dtai52hz/AikoPanel-V1-V3-Merged/main/install.sh) adblock
```
- Nguồn bộ lọc tự động kéo từ GitHub:
  - [`Loyalsoldier/v2ray-rules-dat`](https://github.com/Loyalsoldier/v2ray-rules-dat) (`geosite:category-ads-all`: tổng hợp AdGuard DNS, EasyList, Peter Lowe, Dan Pollock, v2fly)
  - [`bigdargon/hostsVN`](https://github.com/bigdargon/hostsVN) (`option/domain-VN.txt`: mạng quảng cáo Việt Nam như Admicro, Adtima/Zalo Ads, eClick, 24h, Zing...)
  - Bổ sung domain quảng cáo/tracking an toàn của Google/YouTube Ads, Facebook Audience Network & TikTok Ads (đồng thời tự bật `DisableSniffing: false`, `RouteConfigPath`, `OutboundConfigPath`).
- **Lưu ý thực tế:** Chặn ở tầng VPN/Xray chặn rất tốt quảng cáo web, banner, pop-up, app/game, mạng quảng cáo VN và tracker YT/FB. Riêng quảng cáo video phát chung luồng `googlevideo.com` của YouTube và bài "Được tài trợ" phát chung luồng `facebook.com` trong app Facebook không thể chặn 100% ở tầng server mà không làm hỏng video/app (cần kết hợp thêm app/extension phía client như uBlock Origin, ReVanced, AdGuard nếu muốn chặn triệt để 100%).

### Bảng tham số & biến môi trường hỗ trợ

| Tham số CLI | Biến môi trường | Giá trị hỗ trợ |
|---|---|---|
| `--optimize-net` | `OPTIMIZE_NET=1` | Tự bật **BBR + FQ** và tinh chỉnh TCP (`sysctl`) chống tụt tốc & giảm ping |
| `--adblock` | `ENABLE_ADBLOCK=1` | Tự bật chặn quảng cáo (`Loyalsoldier` + `hostsVN` + YT/FB/TikTok ads) cho cả v3 & v1 |
| `--v3-host` | `DVSapiHost` | Domain/URL Web mới v3 (vd: `webmoi.com`) |
| `--v3-key` | `DVSapiKey` | API Key Web mới v3 |
| `--v3-node` | `V3_NODE_ID` | Node ID v3 (1 node hoặc nhiều node: `1,2`) |
| `--v3-type` | `V3_NODE_TYPE` | `0`/`vless`, `1`/`vmess`, `2`/`trojan` *(mặc định)*, `3`/`ss`, `4`/`reality` |
| `--v3-cert-mode` | `V3_CERT_MODE` | `file` *(mặc định, tự chạy cert)*, `http` (Let's Encrypt HTTP-01), `dns` (Cloudflare DNS-01), `none` |
| `--v3-cert-domain` | `V3_CERT_DOMAIN` | Tên miền cấp SSL cho v3 (mặc định dùng `DVSapiHost`) |
| `--v3-cert-expire` | `V3_CERT_EXPIRE` | Số ngày chứng chỉ self-signed v3 (mặc định `3650`) |
| `--v1-host` | `V1_API_HOST` | URL Web cũ v1 (vd: `https://webcu.com`) |
| `--v1-key` | `V1_API_KEY` | API Key Web cũ v1 |
| `--v1-node` | `V1_NODE_ID` | Node ID v1 (1 node hoặc nhiều node: `2,3`) |
| `--v1-type` | `V1_NODE_TYPE` | `0`/`vless`, `1`/`vmess` *(mặc định)*, `2`/`trojan`, `3`/`ss`, `4`/`ss-plugin` |
| `--v1-cert-mode` | `V1_CERT_MODE` | `none` *(mặc định cho port 80)*, `file` *(tự tạo cert)*, `http`, `dns` |
| `--v1-cert-domain` | `V1_CERT_DOMAIN` | Tên miền cấp SSL cho v1 (khi `V1_CERT_MODE != none`) |
| `--v1-speed-limit` | `V1_SPEED_LIMIT` | Giới hạn tốc độ cố định mỗi user v1 tính bằng Mbps (vd: `70`, mặc định `0` = theo Admin) |
| `--v1-device-limit` | `V1_DEVICE_LIMIT` | Giới hạn số thiết bị mỗi user v1 (mặc định `0` = theo Admin) |
| `--v1-dyn-*` | `V1_DYN_LIMIT` / `WARN` / `SPEED` / `DURATION` | Cấu hình `DynamicSpeedConfig` phạt user kéo nặng liên tục trên v1 |
| `--cf-email` | `CF_EMAIL` | Email Cloudflare (chỉ cần khi `CertMode=dns`) |
| `--cf-key` | `CF_API_KEY` | Cloudflare Global API Key (chỉ cần khi `CertMode=dns`) |

Các lệnh hành động hỗ trợ: `all`, `v3`, `v1`, `config-v3`, `config-v1`, `optimize-net`, `adblock`, `status`, `uninstall-v1`, `--help`.

---

## 4. Cách cấu hình Port để không bị trùng trên 1 VPS

Vì cả 2 backend cùng chạy trên 1 VPS nên **không được mở trùng cổng** giữa 2 web:

- **Trên Web mới (v3):** Tạo Node chạy cổng **`443`** (VD: Trojan/VLESS/VMess TLS port `443`, dùng `--v3-cert-mode file` hoặc `dns`/`http`).
- **Trên Web cũ (v1):** Tạo Node chạy cổng **`80`** (hoặc `8080`, `2052`, `2082` nếu dùng Cloudflare) và dùng `--v1-cert-mode none`.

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

- **Không bao giờ ghi thẳng `DVSapiKey`, `V1_API_KEY`, hoặc `CLOUDFLARE_API_KEY` (`CF_API_KEY`) vào file trong repo public.** Luôn truyền qua biến môi trường `export ...` hoặc tham số khi chạy lệnh trên VPS.
- Nếu trước đây bạn từng để lộ API Key của Panel hoặc Global API Key của Cloudflare trong các repo public cũ, hãy **đổi ngay các key đó** trong trang quản trị Panel và Cloudflare.
