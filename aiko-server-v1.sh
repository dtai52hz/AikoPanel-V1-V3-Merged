#!/bin/bash

red='\033[0;31m'
green='\033[0;32m'
yellow='\033[0;33m'
plain='\033[0m'

SERVICE_NAME="Aiko-Server-v1"
BIN_DIR="/usr/local/Aiko-Server-v1"
BIN_PATH="${BIN_DIR}/Aiko-Server"
CONFIG_DIR="/etc/Aiko-Server-v1"
CONFIG_FILE="${CONFIG_DIR}/aiko.yml"
CERT_DIR="${CONFIG_DIR}/cert"
SERVICE_FILE="/etc/systemd/system/${SERVICE_NAME}.service"
CLI_PATH="/usr/bin/aiko-server-v1"

[[ $EUID -ne 0 ]] && echo -e "${red}Lỗi:${plain} Bạn phải chạy script này với quyền root!" && exit 1

check_status() {
    if [[ ! -f "$SERVICE_FILE" ]]; then
        return 2
    fi
    local state
    state=$(systemctl is-active "$SERVICE_NAME" 2>/dev/null)
    if [[ "$state" == "active" ]]; then
        return 0
    else
        return 1
    fi
}

check_install() {
    if [[ ! -f "$BIN_PATH" || ! -f "$SERVICE_FILE" ]]; then
        echo -e "${red}${SERVICE_NAME} chưa được cài đặt.${plain}"
        return 1
    fi
    return 0
}

before_show_menu() {
    echo ""
    read -rp "Nhấn Enter để quay lại menu..." _temp
    show_menu
}

start_service() {
    check_install || { [[ $# -eq 0 ]] && before_show_menu; return 1; }
    check_status
    if [[ $? -eq 0 ]]; then
        echo -e "${green}${SERVICE_NAME} đang chạy sẵn rồi.${plain}"
    else
        systemctl start "$SERVICE_NAME"
        sleep 2
        check_status
        if [[ $? -eq 0 ]]; then
            echo -e "${green}Khởi động ${SERVICE_NAME} thành công.${plain}"
        else
            echo -e "${red}Khởi động ${SERVICE_NAME} thất bại, hãy kiểm tra log bằng lệnh: aiko-server-v1 log${plain}"
        fi
    fi
    [[ $# -eq 0 ]] && before_show_menu
}

stop_service() {
    check_install || { [[ $# -eq 0 ]] && before_show_menu; return 1; }
    systemctl stop "$SERVICE_NAME"
    sleep 1
    check_status
    if [[ $? -ne 0 ]]; then
        echo -e "${green}Đã dừng ${SERVICE_NAME}.${plain}"
    else
        echo -e "${red}Không thể dừng ${SERVICE_NAME}.${plain}"
    fi
    [[ $# -eq 0 ]] && before_show_menu
}

restart_service() {
    check_install || { [[ $# -eq 0 ]] && before_show_menu; return 1; }
    systemctl restart "$SERVICE_NAME"
    sleep 2
    check_status
    if [[ $? -eq 0 ]]; then
        echo -e "${green}Khởi động lại ${SERVICE_NAME} thành công.${plain}"
    else
        echo -e "${red}Khởi động lại ${SERVICE_NAME} thất bại, hãy kiểm tra log bằng lệnh: aiko-server-v1 log${plain}"
    fi
    [[ $# -eq 0 ]] && before_show_menu
}

status_service() {
    check_install || { [[ $# -eq 0 ]] && before_show_menu; return 1; }
    systemctl status "$SERVICE_NAME" --no-pager -l
    [[ $# -eq 0 ]] && before_show_menu
}

enable_service() {
    check_install || { [[ $# -eq 0 ]] && before_show_menu; return 1; }
    systemctl enable "$SERVICE_NAME"
    echo -e "${green}Đã bật tự khởi động cùng hệ thống cho ${SERVICE_NAME}.${plain}"
    [[ $# -eq 0 ]] && before_show_menu
}

disable_service() {
    check_install || { [[ $# -eq 0 ]] && before_show_menu; return 1; }
    systemctl disable "$SERVICE_NAME"
    echo -e "${green}Đã tắt tự khởi động cùng hệ thống cho ${SERVICE_NAME}.${plain}"
    [[ $# -eq 0 ]] && before_show_menu
}

show_log() {
    check_install || { [[ $# -eq 0 ]] && before_show_menu; return 1; }
    journalctl -u "${SERVICE_NAME}.service" -e --no-pager -f
    [[ $# -eq 0 ]] && before_show_menu
}

edit_config() {
    check_install || { [[ $# -eq 0 ]] && before_show_menu; return 1; }
    if command -v nano >/dev/null 2>&1; then
        nano "$CONFIG_FILE"
    elif command -v vi >/dev/null 2>&1; then
        vi "$CONFIG_FILE"
    else
        echo -e "${red}Không tìm thấy trình soạn thảo nano hoặc vi.${plain}"
        [[ $# -eq 0 ]] && before_show_menu
        return 1
    fi
    echo -e "${yellow}Đang khởi động lại ${SERVICE_NAME} để áp dụng cấu hình...${plain}"
    restart_service 0
    [[ $# -eq 0 ]] && before_show_menu
}

show_version() {
    check_install || { [[ $# -eq 0 ]] && before_show_menu; return 1; }
    "$BIN_PATH" version
    [[ $# -eq 0 ]] && before_show_menu
}

generate_cert() {
    mkdir -p "$CERT_DIR"
    echo -e "${yellow}Tạo chứng chỉ SSL cho ${SERVICE_NAME} (lưu tại ${CERT_DIR})${plain}"
    echo "  1. Tạo chứng chỉ tự ký (Self-signed - dùng với Cloudflare Full / nội bộ)"
    echo "  2. Cấp chứng chỉ Let's Encrypt qua acme.sh (HTTP-01, cần port 80 trống và DNS trỏ về VPS)"
    echo "  3. Cấp chứng chỉ Let's Encrypt qua acme.sh (Cloudflare DNS-01)"
    read -rp "Chọn phương thức [1-3, mặc định 1]: " cert_choice
    cert_choice=${cert_choice:-1}

    read -rp "Nhập domain/subdomain cho chứng chỉ (mặc định: example.com): " cert_domain
    cert_domain=${cert_domain:-example.com}

    case "$cert_choice" in
        1)
            if ! command -v openssl >/dev/null 2>&1; then
                echo -e "${red}Chưa cài openssl. Hãy cài openssl trước (apt install openssl -y hoặc yum install openssl -y).${plain}"
                [[ $# -eq 0 ]] && before_show_menu
                return 1
            fi
            openssl req -x509 -nodes -newkey rsa:2048 -days 3650 \
                -keyout "${CERT_DIR}/aiko_server.key" \
                -out "${CERT_DIR}/aiko_server.cert" \
                -subj "/CN=${cert_domain}" >/dev/null 2>&1
            if [[ $? -eq 0 ]]; then
                echo -e "${green}Đã tạo chứng chỉ self-signed tại:${plain}"
                echo "  CertFile: ${CERT_DIR}/aiko_server.cert"
                echo "  KeyFile : ${CERT_DIR}/aiko_server.key"
            else
                echo -e "${red}Tạo chứng chỉ self-signed thất bại.${plain}"
            fi
            ;;
        2)
            if [[ ! -f "$HOME/.acme.sh/acme.sh" ]]; then
                curl -s https://get.acme.sh | sh -s email="cert@${cert_domain}"
            fi
            systemctl stop "$SERVICE_NAME" 2>/dev/null
            "$HOME/.acme.sh/acme.sh" --issue -d "$cert_domain" --standalone --force
            "$HOME/.acme.sh/acme.sh" --install-cert -d "$cert_domain" \
                --key-file "${CERT_DIR}/aiko_server.key" \
                --fullchain-file "${CERT_DIR}/aiko_server.cert"
            systemctl start "$SERVICE_NAME" 2>/dev/null
            echo -e "${green}Hoàn tất cấp chứng chỉ vào ${CERT_DIR}.${plain}"
            ;;
        3)
            read -rp "Nhập CLOUDFLARE_EMAIL: " cf_email
            read -rp "Nhập CLOUDFLARE_API_KEY (Global API Key): " cf_key
            if [[ -z "$cf_email" || -z "$cf_key" ]]; then
                echo -e "${red}Thiếu CLOUDFLARE_EMAIL hoặc CLOUDFLARE_API_KEY.${plain}"
                [[ $# -eq 0 ]] && before_show_menu
                return 1
            fi
            if [[ ! -f "$HOME/.acme.sh/acme.sh" ]]; then
                curl -s https://get.acme.sh | sh -s email="$cf_email"
            fi
            export CF_Email="$cf_email"
            export CF_Key="$cf_key"
            "$HOME/.acme.sh/acme.sh" --issue --dns dns_cf -d "$cert_domain" --force
            "$HOME/.acme.sh/acme.sh" --install-cert -d "$cert_domain" \
                --key-file "${CERT_DIR}/aiko_server.key" \
                --fullchain-file "${CERT_DIR}/aiko_server.cert"
            echo -e "${green}Hoàn tất cấp chứng chỉ Cloudflare DNS vào ${CERT_DIR}.${plain}"
            ;;
        *)
            echo -e "${red}Lựa chọn không hợp lệ.${plain}"
            ;;
    esac
    [[ $# -eq 0 ]] && before_show_menu
}

uninstall_service() {
    read -rp "Bạn có chắc muốn gỡ ${SERVICE_NAME} (Web cũ v1)? (Web mới v3 sẽ KHÔNG bị ảnh hưởng) [y/N]: " ans
    if [[ ! "$ans" =~ ^[yY]$ ]]; then
        echo "Đã hủy gỡ cài đặt."
        [[ $# -eq 0 ]] && before_show_menu
        return 0
    fi
    systemctl stop "$SERVICE_NAME" 2>/dev/null
    systemctl disable "$SERVICE_NAME" 2>/dev/null
    rm -f "$SERVICE_FILE"
    systemctl daemon-reload
    rm -rf "$BIN_DIR"
    rm -rf "$CONFIG_DIR"
    rm -f "$CLI_PATH"
    echo -e "${green}Đã gỡ hoàn toàn ${SERVICE_NAME}. Web mới v3 (Aiko-Server) vẫn giữ nguyên.${plain}"
    exit 0
}

show_usage() {
    echo "Cách dùng aiko-server-v1 (quản lý Web cũ AikoPanel v1):"
    echo "------------------------------------------------------"
    echo "  aiko-server-v1            - Mở menu quản lý"
    echo "  aiko-server-v1 start      - Khởi động ${SERVICE_NAME}"
    echo "  aiko-server-v1 stop       - Dừng ${SERVICE_NAME}"
    echo "  aiko-server-v1 restart    - Khởi động lại ${SERVICE_NAME}"
    echo "  aiko-server-v1 status     - Xem trạng thái ${SERVICE_NAME}"
    echo "  aiko-server-v1 enable     - Bật tự khởi động cùng VPS"
    echo "  aiko-server-v1 disable    - Tắt tự khởi động cùng VPS"
    echo "  aiko-server-v1 log        - Xem log realtime"
    echo "  aiko-server-v1 config     - Sửa ${CONFIG_FILE}"
    echo "  aiko-server-v1 cert       - Tạo/cấp chứng chỉ SSL vào ${CERT_DIR}"
    echo "  aiko-server-v1 version    - Xem phiên bản Aiko-Server v1"
    echo "  aiko-server-v1 uninstall  - Gỡ chỉ riêng Web cũ v1"
    echo "------------------------------------------------------"
}

show_menu() {
    clear
    local v1_status v3_status
    check_status
    case $? in
        0) v1_status="${green}Đang chạy${plain}" ;;
        1) v1_status="${yellow}Đã dừng${plain}" ;;
        *) v1_status="${red}Chưa cài đặt${plain}" ;;
    esac

    if [[ ! -f /etc/systemd/system/Aiko-Server.service ]]; then
        v3_status="${red}Chưa cài đặt${plain}"
    elif [[ "$(systemctl is-active Aiko-Server 2>/dev/null)" == "active" ]]; then
        v3_status="${green}Đang chạy${plain}"
    else
        v3_status="${yellow}Đã dừng${plain}"
    fi

    echo -e "${green}=== QUẢN LÝ AIKO-SERVER V1 (WEB CŨ) ===${plain}"
    echo -e "Trạng thái Web cũ (Aiko-Server-v1): ${v1_status}"
    echo -e "Trạng thái Web mới (Aiko-Server v3): ${v3_status}"
    echo -e "File cấu hình v1: ${CONFIG_FILE}"
    echo "----------------------------------------"
    echo "  1. Khởi động (start)"
    echo "  2. Dừng (stop)"
    echo "  3. Khởi động lại (restart)"
    echo "  4. Xem trạng thái (status)"
    echo "  5. Xem log realtime (log)"
    echo "  6. Chỉnh sửa cấu hình aiko.yml (config)"
    echo "  7. Tạo / cấp chứng chỉ SSL (cert)"
    echo "  8. Bật tự khởi động cùng VPS (enable)"
    echo "  9. Tắt tự khởi động cùng VPS (disable)"
    echo " 10. Kiểm tra phiên bản (version)"
    echo " 11. Gỡ cài đặt chỉ riêng Web cũ v1 (uninstall)"
    echo "  0. Thoát"
    echo "----------------------------------------"
    read -rp "Nhập lựa chọn [0-11]: " choice
    case "$choice" in
        1) start_service ;;
        2) stop_service ;;
        3) restart_service ;;
        4) status_service ;;
        5) show_log ;;
        6) edit_config ;;
        7) generate_cert ;;
        8) enable_service ;;
        9) disable_service ;;
        10) show_version ;;
        11) uninstall_service ;;
        0) exit 0 ;;
        *) echo -e "${red}Lựa chọn không hợp lệ.${plain}"; sleep 1; show_menu ;;
    esac
}

if [[ $# -gt 0 ]]; then
    case "$1" in
        "start") start_service 0 ;;
        "stop") stop_service 0 ;;
        "restart") restart_service 0 ;;
        "status") status_service 0 ;;
        "enable") enable_service 0 ;;
        "disable") disable_service 0 ;;
        "log") show_log 0 ;;
        "config") edit_config 0 ;;
        "cert") generate_cert 0 ;;
        "version") show_version 0 ;;
        "uninstall") uninstall_service 0 ;;
        *) show_usage ;;
    esac
else
    show_menu
fi
