#!/bin/bash

red='\033[0;31m'
green='\033[0;32m'
yellow='\033[0;33m'
cyan='\033[0;36m'
plain='\033[0m'

V1_SERVICE="Aiko-Server-v1"
V1_BIN_DIR="/usr/local/Aiko-Server-v1"
V1_BIN_PATH="${V1_BIN_DIR}/Aiko-Server"
V1_CONFIG_DIR="/etc/Aiko-Server-v1"
V1_CONFIG_FILE="${V1_CONFIG_DIR}/aiko.yml"
V1_CERT_DIR="${V1_CONFIG_DIR}/cert"
V1_SERVICE_FILE="/etc/systemd/system/${V1_SERVICE}.service"
V1_CLI_PATH="/usr/bin/aiko-server-v1"

V3_SERVICE="Aiko-Server"
V3_BIN_DIR="/usr/local/Aiko-Server"
V3_BIN_PATH="${V3_BIN_DIR}/Aiko-Server"
V3_CONFIG_DIR="/etc/Aiko-Server"
V3_CONFIG_FILE="${V3_CONFIG_DIR}/aiko.yml"
V3_CERT_DIR="${V3_CONFIG_DIR}/cert"
V3_SERVICE_FILE="/etc/systemd/system/${V3_SERVICE}.service"
V3_CLI_PATH="/usr/bin/Aiko-Server"
V3_CLI_LINK="/usr/bin/aiko-server"
DVS_FALLBACK_ZIP_URL="https://github.com/dvsteam/Server-AikoPanel/raw/main/dvsteam.zip"
V3_CLI_FALLBACK_URL="https://raw.githubusercontent.com/dvsteam/Server-AikoPanel/main/Aiko-Server.sh"

SCRIPT_SOURCE="${BASH_SOURCE[0]:-$0}"
SCRIPT_DIR=""
if [[ -f "$SCRIPT_SOURCE" ]]; then
    SCRIPT_DIR="$(cd "$(dirname "$SCRIPT_SOURCE")" && pwd)"
fi

detect_os_arch() {
    if [[ -f /etc/redhat-release ]]; then
        release="centos"
    elif grep -Eqi "debian" /etc/issue /proc/version 2>/dev/null; then
        release="debian"
    elif grep -Eqi "ubuntu" /etc/issue /proc/version 2>/dev/null; then
        release="ubuntu"
    elif grep -Eqi "centos|red hat|redhat|rocky|alma|oracle linux" /etc/issue /proc/version 2>/dev/null; then
        release="centos"
    else
        echo -e "${red}Không nhận diện được hệ điều hành. Chỉ hỗ trợ Debian / Ubuntu / CentOS / Rocky / Alma.${plain}"
        exit 1
    fi

    local raw_arch
    raw_arch=$(uname -m)
    case "$raw_arch" in
        x86_64|x64|amd64) arch="64" ;;
        aarch64|arm64) arch="arm64-v8a" ;;
        s390x) arch="s390x" ;;
        *)
            arch="64"
            echo -e "${yellow}Không nhận diện được kiến trúc (${raw_arch}), mặc định dùng: ${arch}${plain}"
            ;;
    esac

    if [[ "$(getconf LONG_BIT 2>/dev/null)" != "64" && "$raw_arch" != "x86_64" && "$raw_arch" != "aarch64" && "$raw_arch" != "s390x" ]]; then
        echo -e "${red}Phần mềm chỉ hỗ trợ hệ điều hành 64-bit.${plain}"
        exit 2
    fi
}

install_base() {
    echo -e "${cyan}[*] Đang kiểm tra và cài đặt các gói cần thiết...${plain}"
    if [[ "$release" == "centos" ]]; then
        if command -v dnf >/dev/null 2>&1; then
            dnf install -y epel-release >/dev/null 2>&1 || true
            dnf install -y wget curl unzip tar crontabs socat openssl
        else
            yum install -y epel-release >/dev/null 2>&1 || true
            yum install -y wget curl unzip tar crontabs socat openssl
        fi
    else
        apt-get update -y
        apt-get install -y wget curl unzip tar cron socat openssl
    fi
}

normalize_host_no_scheme() {
    local host="$1"
    host="${host#http://}"
    host="${host#https://}"
    host="${host%/}"
    echo "$host"
}

normalize_host_with_scheme() {
    local host="$1"
    host="${host%/}"
    if [[ ! "$host" =~ ^https?:// ]]; then
        host="https://${host}"
    fi
    echo "$host"
}

map_v3_node_type() {
    local raw="$1"
    local lowered
    lowered=$(echo "$raw" | tr '[:upper:]' '[:lower:]')
    local default_reality="${V3_REALITY:-false}"
    case "$lowered" in
        0|vless)
            V3_MAPPED_TYPE="V2ray"
            V3_MAPPED_VLESS="true"
            V3_MAPPED_REALITY="$default_reality"
            V3_MAPPED_DISABLE_LOCAL_REALITY="$default_reality"
            ;;
        1|vmess|v2ray)
            V3_MAPPED_TYPE="V2ray"
            V3_MAPPED_VLESS="false"
            V3_MAPPED_REALITY="false"
            V3_MAPPED_DISABLE_LOCAL_REALITY="false"
            ;;
        2|trojan)
            V3_MAPPED_TYPE="Trojan"
            V3_MAPPED_VLESS="false"
            V3_MAPPED_REALITY="false"
            V3_MAPPED_DISABLE_LOCAL_REALITY="false"
            ;;
        3|ss|shadowsocks)
            V3_MAPPED_TYPE="Shadowsocks"
            V3_MAPPED_VLESS="false"
            V3_MAPPED_REALITY="false"
            V3_MAPPED_DISABLE_LOCAL_REALITY="false"
            ;;
        4|vless-reality|reality)
            V3_MAPPED_TYPE="V2ray"
            V3_MAPPED_VLESS="true"
            V3_MAPPED_REALITY="true"
            V3_MAPPED_DISABLE_LOCAL_REALITY="true"
            ;;
        *)
            return 1
            ;;
    esac
    return 0
}

issue_ssl_cert() {
    local cert_dir="$1"
    local cert_mode="$2"
    local cert_domain="${3:-aikopanel.com}"
    local expire_days="${4:-3650}"
    local cf_email="${5:-}"
    local cf_api_key="${6:-}"
    local use_v3_bin="${7:-0}"

    mkdir -p "$cert_dir"
    local cert_file="${cert_dir}/aiko_server.cert"
    local key_file="${cert_dir}/aiko_server.key"

    case "$cert_mode" in
        file|self)
            echo -e "${cyan}[*] Đang tạo chứng chỉ SSL (${cert_domain}, ${expire_days} ngày) vào ${cert_dir}...${plain}"
            if [[ "$use_v3_bin" == "1" && -x "$V3_BIN_PATH" ]]; then
                "$V3_BIN_PATH" cert --domain "$cert_domain" --expire "$expire_days" || true
            fi
            if [[ ! -s "$cert_file" || ! -s "$key_file" ]]; then
                if ! command -v openssl >/dev/null 2>&1; then
                    echo -e "${red}Chưa cài openssl để tạo chứng chỉ SSL.${plain}"
                    return 1
                fi
                openssl req -x509 -nodes -newkey rsa:2048 -days "$expire_days" \
                    -keyout "$key_file" \
                    -out "$cert_file" \
                    -subj "/CN=${cert_domain}" >/dev/null 2>&1 || {
                    echo -e "${red}Tạo chứng chỉ self-signed thất bại.${plain}"
                    return 1
                }
            fi
            echo -e "${green}[✓] Đã tạo chứng chỉ SSL: ${cert_file} & ${key_file}${plain}"
            ;;
        http)
            echo -e "${cyan}[*] Đang cấp chứng chỉ Let's Encrypt HTTP-01 cho ${cert_domain} vào ${cert_dir}...${plain}"
            if [[ ! -f "$HOME/.acme.sh/acme.sh" ]]; then
                curl -s https://get.acme.sh | sh -s email="cert@${cert_domain}"
            fi
            systemctl stop "$V3_SERVICE" "$V1_SERVICE" 2>/dev/null || true
            "$HOME/.acme.sh/acme.sh" --issue -d "$cert_domain" --standalone --force || return 1
            "$HOME/.acme.sh/acme.sh" --install-cert -d "$cert_domain" \
                --key-file "$key_file" \
                --fullchain-file "$cert_file" || return 1
            echo -e "${green}[✓] Đã cấp chứng chỉ Let's Encrypt HTTP-01 vào ${cert_dir}.${plain}"
            ;;
        dns)
            if [[ -z "$cf_email" || -z "$cf_api_key" ]]; then
                echo -e "${red}CertMode=dns cần CF_EMAIL và CF_API_KEY.${plain}"
                return 1
            fi
            echo -e "${cyan}[*] Đang cấp chứng chỉ Let's Encrypt Cloudflare DNS-01 cho ${cert_domain} vào ${cert_dir}...${plain}"
            if [[ ! -f "$HOME/.acme.sh/acme.sh" ]]; then
                curl -s https://get.acme.sh | sh -s email="$cf_email"
            fi
            CF_Email="$cf_email" CF_Key="$cf_api_key" \
                "$HOME/.acme.sh/acme.sh" --issue --dns dns_cf -d "$cert_domain" --force || return 1
            "$HOME/.acme.sh/acme.sh" --install-cert -d "$cert_domain" \
                --key-file "$key_file" \
                --fullchain-file "$cert_file" || return 1
            echo -e "${green}[✓] Đã cấp chứng chỉ Cloudflare DNS-01 vào ${cert_dir}.${plain}"
            ;;
        none)
            return 0
            ;;
        *)
            echo -e "${red}Chế độ cert không hợp lệ: ${cert_mode}${plain}"
            return 1
            ;;
    esac
    return 0
}

install_v3_binary() {
    echo -e "${cyan}[*] Đang cài đặt binary Aiko-Server v3 vào ${V3_BIN_DIR}...${plain}"
    rm -rf "$V3_BIN_DIR"
    mkdir -p "$V3_BIN_DIR" "$V3_CONFIG_DIR" "$V3_CERT_DIR"

    local last_version
    last_version=$(curl -Ls "https://api.github.com/repos/AikoPanel/AikoServer/releases/latest" | grep '"tag_name":' | sed -E 's/.*"([^"]+)".*/\1/')
    if [[ -z "$last_version" ]]; then
        echo -e "${red}Không thể kiểm tra phiên bản mới nhất của AikoPanel/AikoServer (có thể GitHub API bị giới hạn).${plain}"
        return 1
    fi

    echo -e "${cyan}[*] Phiên bản AikoServer v3 mới nhất: ${last_version}${plain}"
    local dl_url="https://github.com/AikoPanel/AikoServer/releases/download/${last_version}/Aiko-Server-linux-${arch}.zip"
    if ! wget -q --no-check-certificate -O "${V3_BIN_DIR}/Aiko-Server-linux.zip" "$dl_url"; then
        echo -e "${red}Không thể tải ${dl_url}.${plain}"
        return 1
    fi

    unzip -o -q "${V3_BIN_DIR}/Aiko-Server-linux.zip" -d "$V3_BIN_DIR"
    rm -f "${V3_BIN_DIR}/Aiko-Server-linux.zip"

    if [[ ! -f "$V3_BIN_PATH" ]]; then
        echo -e "${red}Không tìm thấy binary ${V3_BIN_PATH} sau khi giải nén.${plain}"
        return 1
    fi
    chmod +x "$V3_BIN_PATH"

    [[ -f "${V3_BIN_DIR}/geoip.dat" ]] && cp -f "${V3_BIN_DIR}/geoip.dat" "${V3_CONFIG_DIR}/"
    [[ -f "${V3_BIN_DIR}/geosite.dat" ]] && cp -f "${V3_BIN_DIR}/geosite.dat" "${V3_CONFIG_DIR}/"
    for cfg in dns.json route.json custom_outbound.json custom_inbound.json AikoBlock; do
        if [[ -f "${V3_BIN_DIR}/${cfg}" && ! -f "${V3_CONFIG_DIR}/${cfg}" ]]; then
            cp "${V3_BIN_DIR}/${cfg}" "${V3_CONFIG_DIR}/"
        fi
    done

    if ! wget -q --no-check-certificate -O "$V3_SERVICE_FILE" "https://github.com/AikoPanel/AikoServer/raw/master/Aiko-Server.service"; then
        cat <<EOF > "$V3_SERVICE_FILE"
[Unit]
Description=Aiko-Server Service
After=network.target nss-lookup.target
Wants=network.target

[Service]
User=root
Group=root
Type=simple
LimitAS=infinity
LimitRSS=infinity
LimitCORE=infinity
LimitNOFILE=999999
WorkingDirectory=${V3_BIN_DIR}/
ExecStart=${V3_BIN_PATH} server --config ${V3_CONFIG_FILE}
Restart=on-failure
RestartSec=10

[Install]
WantedBy=multi-user.target
EOF
    fi

    if [[ -n "$SCRIPT_DIR" && -f "${SCRIPT_DIR}/v3/Aiko-Server.sh" ]]; then
        cp -f "${SCRIPT_DIR}/v3/Aiko-Server.sh" "$V3_CLI_PATH"
    elif [[ -n "${REPO_RAW_BASE:-}" ]] && curl -fsSL "${REPO_RAW_BASE%/}/v3/Aiko-Server.sh" -o "$V3_CLI_PATH" && head -n 1 "$V3_CLI_PATH" | grep -q '^#!/bin/bash'; then
        true
    else
        curl -fsSL "$V3_CLI_FALLBACK_URL" -o "$V3_CLI_PATH" || true
    fi

    if [[ -f "$V3_CLI_PATH" ]]; then
        chmod +x "$V3_CLI_PATH"
        ln -sf "$V3_CLI_PATH" "$V3_CLI_LINK"
        chmod +x "$V3_CLI_LINK"
    fi

    systemctl daemon-reload
    systemctl enable "$V3_SERVICE" >/dev/null 2>&1
    echo -e "${green}[✓] Đã cài xong binary ${V3_SERVICE} (${last_version}).${plain}"
    return 0
}

configure_v3_nodes() {
    mkdir -p "$V3_CONFIG_DIR" "$V3_CERT_DIR"
    echo ""
    echo -e "${green}=== CẤU HÌNH NODE & CERT CHO WEB MỚI (AikoPanel v3) ===${plain}"

    local raw_host="${DVSapiHost:-}"
    local dvs_key="${DVSapiKey:-}"
    if [[ -z "$raw_host" ]]; then
        read -rp "Nhập domain/URL Web mới v3 (ví dụ: webmoi.com): " raw_host
    fi
    if [[ -z "$dvs_key" ]]; then
        read -rp "Nhập ApiKey của Web mới v3 (DVSapiKey): " dvs_key
    fi
    if [[ -z "$raw_host" || -z "$dvs_key" ]]; then
        echo -e "${red}Thiếu DVSapiHost hoặc DVSapiKey cho Web mới v3.${plain}"
        return 1
    fi

    local dvs_host_clean dvs_api_url
    dvs_host_clean=$(normalize_host_no_scheme "$raw_host")
    dvs_api_url=$(normalize_host_with_scheme "$raw_host")

    local v3_nodes_raw="${V3_NODE_ID:-}"
    local v3_types_raw="${V3_NODE_TYPE:-}"
    local v3_cert_mode="${V3_CERT_MODE:-}"
    local v3_cert_domain="${V3_CERT_DOMAIN:-}"
    local v3_cert_expire="${V3_CERT_EXPIRE:-3650}"

    if [[ -z "$v3_nodes_raw" ]]; then
        read -rp "Nhập Node ID Web mới v3 (nhiều node cách nhau bằng dấu phẩy, vd: 1 hoặc 1,2): " v3_nodes_raw
    fi
    v3_nodes_raw=$(echo "$v3_nodes_raw" | tr -d ' ')
    if [[ -z "$v3_nodes_raw" ]]; then
        echo -e "${red}Thiếu V3_NODE_ID.${plain}"
        return 1
    fi

    if [[ -z "$v3_types_raw" ]]; then
        if [[ -n "${V3_NODE_ID:-}" ]]; then
            v3_types_raw="2"
        else
            read -rp "Nhập giao thức Web mới v3 (0: VLESS, 1: VMess, 2: Trojan, 3: Shadowsocks, 4: VLESS-REALITY) [mặc định 2 - Trojan]: " v3_types_raw
            v3_types_raw=${v3_types_raw:-2}
        fi
    fi
    v3_types_raw=$(echo "$v3_types_raw" | tr -d ' ')

    if [[ -z "$v3_cert_mode" ]]; then
        if [[ -n "${V3_NODE_ID:-}" ]]; then
            v3_cert_mode="file"
        else
            read -rp "Chế độ Cert cho Web mới v3 (file / http / dns / none) [mặc định file - tự tạo cert luôn]: " v3_cert_mode
            v3_cert_mode=${v3_cert_mode:-file}
        fi
    fi

    local yaml_cert_mode="none"
    if [[ "$v3_cert_mode" != "none" ]]; then
        if [[ -z "$v3_cert_domain" ]]; then
            if [[ -n "${V3_NODE_ID:-}" ]]; then
                v3_cert_domain="${dvs_host_clean:-aikopanel.com}"
            else
                read -rp "Nhập domain cho chứng chỉ SSL v3 [mặc định ${dvs_host_clean:-aikopanel.com}]: " v3_cert_domain
                v3_cert_domain=${v3_cert_domain:-${dvs_host_clean:-aikopanel.com}}
            fi
        fi

        local cf_email="${CF_EMAIL:-}"
        local cf_api_key="${CF_API_KEY:-}"
        if [[ "$v3_cert_mode" == "dns" ]]; then
            [[ -z "$cf_email" ]] && read -rp "Nhập CLOUDFLARE_EMAIL: " cf_email
            [[ -z "$cf_api_key" ]] && read -rp "Nhập CLOUDFLARE_API_KEY: " cf_api_key
        fi

        issue_ssl_cert "$V3_CERT_DIR" "$v3_cert_mode" "$v3_cert_domain" "$v3_cert_expire" "$cf_email" "$cf_api_key" "1" || return 1
        yaml_cert_mode="file"
    fi

    if [[ -f "$V3_CONFIG_FILE" ]]; then
        cp -f "$V3_CONFIG_FILE" "${V3_CONFIG_FILE}.bak"
        echo -e "${yellow}Đã sao lưu cấu hình v3 cũ sang ${V3_CONFIG_FILE}.bak${plain}"
    fi

    echo "Nodes:" > "$V3_CONFIG_FILE"

    local IFS=','
    read -ra v3_node_arr <<< "$v3_nodes_raw"
    read -ra v3_type_arr <<< "$v3_types_raw"
    unset IFS

    local idx=0
    while [[ $idx -lt ${#v3_node_arr[@]} ]]; do
        local nid="${v3_node_arr[$idx]}"
        local ntype="${v3_type_arr[$idx]:-${v3_type_arr[0]:-2}}"
        if [[ ! "$nid" =~ ^[0-9]+$ ]]; then
            echo -e "${red}V3 Node ID không hợp lệ: ${nid}${plain}"
            return 1
        fi
        if ! map_v3_node_type "$ntype"; then
            echo -e "${red}Giao thức V3 không hợp lệ: ${ntype} (hỗ trợ: 0/vless, 1/vmess, 2/trojan, 3/ss, 4/reality)${plain}"
            return 1
        fi

        cat <<EOF >> "$V3_CONFIG_FILE"
  - PanelType: "AikoPanel"
    ApiConfig:
      ApiHost: "${dvs_api_url}"
      ApiKey: "${dvs_key}"
      NodeID: ${nid}
      NodeType: ${V3_MAPPED_TYPE}
      Timeout: 30
      EnableVless: ${V3_MAPPED_VLESS}
      RuleListPath:
    ControllerConfig:
      DeviceOnlineMinTraffic: 100
      EnableProxyProtocol: false
      DisableLocalREALITYConfig: ${V3_MAPPED_DISABLE_LOCAL_REALITY}
      EnableREALITY: ${V3_MAPPED_REALITY}
      REALITYConfigs:
        Show: true
      CertConfig:
        CertMode: ${yaml_cert_mode}
        CertDomain: "${v3_cert_domain}"
        CertFile: ${V3_CERT_DIR}/aiko_server.cert
        KeyFile: ${V3_CERT_DIR}/aiko_server.key
EOF
        echo -e "${cyan}[+] Node v3 #${nid}: ${V3_MAPPED_TYPE} (EnableVless=${V3_MAPPED_VLESS}, REALITY=${V3_MAPPED_REALITY}, CertMode=${yaml_cert_mode})${plain}"
        idx=$((idx + 1))
    done

    echo -e "${cyan}[*] Đang khởi động lại ${V3_SERVICE}...${plain}"
    systemctl daemon-reload
    systemctl enable "$V3_SERVICE" >/dev/null 2>&1
    systemctl restart "$V3_SERVICE"
    sleep 2

    if [[ "$(systemctl is-active "$V3_SERVICE" 2>/dev/null)" == "active" ]]; then
        echo -e "${green}[✓] ${V3_SERVICE} (Web mới v3) đã chạy thành công!${plain}"
    else
        echo -e "${red}[!] ${V3_SERVICE} chưa khởi động được. Xem log bằng lệnh: aiko-server log${plain}"
    fi
    return 0
}

install_v3_dvs() {
    echo ""
    echo -e "${green}=== BƯỚC 1: CÀI ĐẶT WEB MỚI (AikoPanel v3) ===${plain}"

    if [[ -n "${V3_NODE_ID:-}" ]]; then
        install_v3_binary || return 1
        configure_v3_nodes || return 1
        return 0
    fi

    local dvs_host="${DVSapiHost:-}"
    local dvs_key="${DVSapiKey:-}"

    if [[ -z "$dvs_host" ]]; then
        read -rp "Nhập domain Web mới v3 (ví dụ: webmoi.com, không cần https://): " dvs_host
    fi
    dvs_host=$(normalize_host_no_scheme "$dvs_host")

    if [[ -z "$dvs_key" ]]; then
        read -rp "Nhập ApiKey của Web mới v3 (DVSapiKey): " dvs_key
    fi

    if [[ -z "$dvs_host" || -z "$dvs_key" ]]; then
        echo -e "${red}Thiếu DVSapiHost hoặc DVSapiKey cho Web mới v3.${plain}"
        return 1
    fi

    export DVSapiHost="$dvs_host"
    export DVSapiKey="$dvs_key"

    local work_dir="/tmp/dvs_install_$$"
    mkdir -p "$work_dir"

    local zip_ready=0
    if [[ -n "$SCRIPT_DIR" && -f "${SCRIPT_DIR}/v3/dvsteam.zip" ]]; then
        echo -e "${cyan}[*] Sử dụng v3/dvsteam.zip có sẵn trong repo local cho Web mới (${DVSapiHost})...${plain}"
        if cp -f "${SCRIPT_DIR}/v3/dvsteam.zip" "${work_dir}/dvsteam.zip"; then
            zip_ready=1
        fi
    fi

    if [[ $zip_ready -eq 0 && -n "${REPO_RAW_BASE:-}" ]]; then
        local custom_zip_url="${REPO_RAW_BASE%/}/v3/dvsteam.zip"
        echo -e "${cyan}[*] Đang tải dvsteam.zip từ REPO_RAW_BASE (${custom_zip_url})...${plain}"
        if wget -q --no-check-certificate -O "${work_dir}/dvsteam.zip" "$custom_zip_url"; then
            zip_ready=1
        else
            echo -e "${yellow}[!] Tải từ REPO_RAW_BASE thất bại, chuyển sang nguồn dự phòng...${plain}"
        fi
    fi

    if [[ $zip_ready -eq 0 ]]; then
        echo -e "${cyan}[*] Đang tải dvsteam.zip từ repo gốc dvsteam/Server-AikoPanel cho Web mới (${DVSapiHost})...${plain}"
        if wget -q --no-check-certificate -O "${work_dir}/dvsteam.zip" "$DVS_FALLBACK_ZIP_URL"; then
            zip_ready=1
        fi
    fi

    if [[ $zip_ready -eq 0 ]]; then
        echo -e "${red}Tải dvsteam.zip thất bại.${plain}"
        rm -rf "$work_dir"
        return 1
    fi

    if ! unzip -o -q "${work_dir}/dvsteam.zip" -d "$work_dir"; then
        echo -e "${red}Giải nén dvsteam.zip thất bại.${plain}"
        rm -rf "$work_dir"
        return 1
    fi

    if [[ ! -f "${work_dir}/dvsteam" ]]; then
        echo -e "${red}Không tìm thấy file thực thi dvsteam sau khi giải nén.${plain}"
        rm -rf "$work_dir"
        return 1
    fi

    chmod +x "${work_dir}/dvsteam"
    echo -e "${cyan}[*] Đang chạy trình cài đặt Web mới v3 (dvsteam)...${plain}"
    ( cd "$work_dir" && ./dvsteam )
    local rc=$?

    rm -rf "$work_dir"

    if [[ $rc -ne 0 ]]; then
        echo -e "${red}Trình cài đặt dvsteam kết thúc với mã lỗi ${rc}.${plain}"
        return $rc
    fi

    echo -e "${green}[✓] Hoàn tất cài đặt Web mới v3 (service: ${V3_SERVICE}, config: /etc/Aiko-Server/aiko.yml).${plain}"
    return 0
}

write_v1_cli() {
    if [[ -n "$SCRIPT_DIR" && -f "${SCRIPT_DIR}/v1/aiko-server-v1.sh" ]]; then
        cp -f "${SCRIPT_DIR}/v1/aiko-server-v1.sh" "$V1_CLI_PATH"
        chmod +x "$V1_CLI_PATH"
        return 0
    fi

    if [[ -n "${REPO_RAW_BASE:-}" ]]; then
        local custom_cli_url="${REPO_RAW_BASE%/}/v1/aiko-server-v1.sh"
        if curl -fsSL "$custom_cli_url" -o "$V1_CLI_PATH" && head -n 1 "$V1_CLI_PATH" | grep -q '^#!/bin/bash'; then
            chmod +x "$V1_CLI_PATH"
            return 0
        fi
    fi

    cat <<'AIKO_V1_CLI_EOF' > "$V1_CLI_PATH"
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
AIKO_V1_CLI_EOF
    chmod +x "$V1_CLI_PATH"
}

install_v1_binary() {
    echo ""
    echo -e "${green}=== CÀI ĐẶT BACKEND WEB CŨ (AikoPanel v1 - Tách riêng service) ===${plain}"

    rm -rf "$V1_BIN_DIR"
    mkdir -p "$V1_BIN_DIR"
    mkdir -p "$V1_CONFIG_DIR"
    mkdir -p "$V1_CERT_DIR"

    local last_version
    last_version=$(curl -Ls "https://api.github.com/repos/AikoPanelv1/Aiko-Server/releases/latest" | grep '"tag_name":' | sed -E 's/.*"([^"]+)".*/\1/')
    if [[ -z "$last_version" ]]; then
        last_version="v1.9.1"
        echo -e "${yellow}Không lấy được bản mới nhất từ GitHub API (có thể bị rate-limit), dùng mặc định: ${last_version}${plain}"
    else
        echo -e "${cyan}[*] Phiên bản Aiko-Server v1 mới nhất: ${last_version}${plain}"
    fi

    local dl_url="https://github.com/AikoPanelv1/Aiko-Server/releases/download/${last_version}/Aiko-Server-linux-${arch}.zip"
    if ! wget -q --no-check-certificate -O "${V1_BIN_DIR}/Aiko-Server-linux.zip" "$dl_url"; then
        echo -e "${red}Không thể tải ${dl_url}.${plain}"
        return 1
    fi

    unzip -o -q "${V1_BIN_DIR}/Aiko-Server-linux.zip" -d "$V1_BIN_DIR"
    rm -f "${V1_BIN_DIR}/Aiko-Server-linux.zip"

    if [[ ! -f "$V1_BIN_PATH" ]]; then
        echo -e "${red}Không tìm thấy binary ${V1_BIN_PATH} sau khi giải nén.${plain}"
        return 1
    fi
    chmod +x "$V1_BIN_PATH"

    [[ -f "${V1_BIN_DIR}/geoip.dat" ]] && cp -f "${V1_BIN_DIR}/geoip.dat" "${V1_CONFIG_DIR}/"
    [[ -f "${V1_BIN_DIR}/geosite.dat" ]] && cp -f "${V1_BIN_DIR}/geosite.dat" "${V1_CONFIG_DIR}/"

    for cfg in dns.json route.json custom_outbound.json custom_inbound.json AikoBlock; do
        if [[ -f "${V1_BIN_DIR}/${cfg}" && ! -f "${V1_CONFIG_DIR}/${cfg}" ]]; then
            cp "${V1_BIN_DIR}/${cfg}" "${V1_CONFIG_DIR}/"
        fi
    done

    cat <<EOF > "$V1_SERVICE_FILE"
[Unit]
Description=Aiko-Server v1 Service (Web cu)
After=network.target nss-lookup.target
Wants=network.target

[Service]
User=root
Group=root
Type=simple
LimitAS=infinity
LimitRSS=infinity
LimitCORE=infinity
LimitNOFILE=999999
WorkingDirectory=${V1_BIN_DIR}/
ExecStart=${V1_BIN_PATH} --config ${V1_CONFIG_FILE}
Restart=on-failure
RestartSec=10

[Install]
WantedBy=multi-user.target
EOF

    write_v1_cli
    systemctl daemon-reload
    systemctl enable "$V1_SERVICE" >/dev/null 2>&1

    echo -e "${green}[✓] Đã cài xong binary ${V1_SERVICE} (${last_version}) tại ${V1_BIN_DIR}.${plain}"
    return 0
}

map_node_type() {
    local raw="$1"
    local lowered
    lowered=$(echo "$raw" | tr '[:upper:]' '[:lower:]')
    case "$lowered" in
        0|vless)
            MAPPED_NODE_TYPE="V2ray"
            MAPPED_ENABLE_VLESS="true"
            ;;
        1|vmess|v2ray)
            MAPPED_NODE_TYPE="V2ray"
            MAPPED_ENABLE_VLESS="false"
            ;;
        2|trojan)
            MAPPED_NODE_TYPE="Trojan"
            MAPPED_ENABLE_VLESS="false"
            ;;
        3|ss|shadowsocks)
            MAPPED_NODE_TYPE="Shadowsocks"
            MAPPED_ENABLE_VLESS="false"
            ;;
        4|ss-plugin|shadowsocks-plugin)
            MAPPED_NODE_TYPE="Shadowsocks-Plugin"
            MAPPED_ENABLE_VLESS="false"
            ;;
        *)
            return 1
            ;;
    esac
    return 0
}

write_v1_node_yaml() {
    local v1_host="$1"
    local v1_key="$2"
    local node_id="$3"
    local node_type="$4"
    local enable_vless="$5"
    local cert_mode="$6"
    local cert_domain="$7"
    local cf_email="$8"
    local cf_api_key="$9"

    cat <<EOF >> "$V1_CONFIG_FILE"
  - PanelType: "AikoPanel"
    ApiConfig:
      ApiHost: "${v1_host}"
      ApiKey: "${v1_key}"
      NodeID: ${node_id}
      NodeType: ${node_type}
      Timeout: 30
      EnableVless: ${enable_vless}
      EnableXTLS: false
      SpeedLimit: 0
      DeviceLimit: 0
      RuleListPath: # ${V1_CONFIG_DIR}/rulelist
    ControllerConfig:
      ListenIP: 0.0.0.0
      SendIP: 0.0.0.0
      UpdatePeriodic: 60
      EnableDNS: false
      DNSType: AsIs
      EnableProxyProtocol: false
      DisableSniffing: true
      DynamicSpeedConfig:
        Limit: 0
        WarnTimes: 0
        LimitSpeed: 0
        LimitDuration: 0
      RedisConfig:
        Enable: false
        RedisAddr: 0
        RedisPassword: PASSWORD
        RedisDB: 0
        Timeout: 5
        Expiry: 60
      EnableFallback: false
      FallBackConfigs:
        - SNI:
          Alpn:
          Path:
          Dest: 80
          ProxyProtocolVer: 0
      EnableREALITY: false
      CertConfig:
        CertMode: ${cert_mode}
        CertDomain: "${cert_domain}"
        CertFile: ${V1_CERT_DIR}/aiko_server.cert
        KeyFile: ${V1_CERT_DIR}/aiko_server.key
        Provider: cloudflare
        Email: "${cf_email}"
        DNSEnv:
          CLOUDFLARE_EMAIL: "${cf_email}"
          CLOUDFLARE_API_KEY: "${cf_api_key}"
EOF
}

configure_v1_nodes() {
    mkdir -p "$V1_CONFIG_DIR" "$V1_CERT_DIR"

    echo ""
    echo -e "${green}=== CẤU HÌNH NODE CHO WEB CŨ (AikoPanel v1) ===${plain}"
    echo -e "${yellow}Lưu ý tránh trùng Port:${plain} Nếu Web mới (v3) đang chạy port 443, bạn nên cấu hình Node trên Web cũ (v1) chạy port 80 (hoặc 8080/2052) với CertMode = none."

    local v1_host="${V1_API_HOST:-}"
    local v1_key="${V1_API_KEY:-}"

    if [[ -z "$v1_host" ]]; then
        read -rp "Nhập URL Web cũ v1 (ví dụ: https://webcu.com): " v1_host
    fi
    v1_host=$(normalize_host_with_scheme "$v1_host")

    if [[ -z "$v1_key" ]]; then
        read -rp "Nhập ApiKey của Web cũ v1: " v1_key
    fi

    if [[ -z "$v1_host" || -z "$v1_key" ]]; then
        echo -e "${red}Thiếu V1_API_HOST hoặc V1_API_KEY.${plain}"
        return 1
    fi

    if [[ -f "$V1_CONFIG_FILE" ]]; then
        cp -f "$V1_CONFIG_FILE" "${V1_CONFIG_FILE}.bak"
        echo -e "${yellow}Đã sao lưu file cũ sang ${V1_CONFIG_FILE}.bak${plain}"
    fi

    cat <<EOF > "$V1_CONFIG_FILE"
Log:
  Level: warning
  AccessPath: # ${V1_CONFIG_DIR}/access.log
  ErrorPath: # ${V1_CONFIG_DIR}/error.log
DnsConfigPath: # ${V1_CONFIG_DIR}/dns.json
RouteConfigPath: # ${V1_CONFIG_DIR}/route.json
InboundConfigPath: # ${V1_CONFIG_DIR}/custom_inbound.json
OutboundConfigPath: # ${V1_CONFIG_DIR}/custom_outbound.json
Nodes:
EOF

    if [[ -n "${V1_NODE_ID:-}" ]]; then
        local v1_nodes_raw v1_types_raw cert_mode cert_domain cert_expire cf_email cf_api_key
        v1_nodes_raw=$(echo "$V1_NODE_ID" | tr -d ' ')
        v1_types_raw=$(echo "${V1_NODE_TYPE:-1}" | tr -d ' ')
        cert_mode="${V1_CERT_MODE:-none}"
        cert_domain="${V1_CERT_DOMAIN:-}"
        cert_expire="${V1_CERT_EXPIRE:-3650}"
        cf_email="${CF_EMAIL:-}"
        cf_api_key="${CF_API_KEY:-}"

        case "$cert_mode" in
            none|file|http|dns) ;;
            *)
                echo -e "${red}V1_CERT_MODE không hợp lệ: ${cert_mode} (hỗ trợ: none, file, http, dns).${plain}"
                return 1
                ;;
        esac

        if [[ "$cert_mode" == "file" ]]; then
            cert_domain="${cert_domain:-$(normalize_host_no_scheme "$v1_host")}"
            issue_ssl_cert "$V1_CERT_DIR" "file" "$cert_domain" "$cert_expire" "" "" "0" || return 1
        elif [[ "$cert_mode" == "dns" ]]; then
            [[ -z "$cf_email" ]] && read -rp "Nhập CLOUDFLARE_EMAIL: " cf_email
            [[ -z "$cf_api_key" ]] && read -rp "Nhập CLOUDFLARE_API_KEY: " cf_api_key
        fi

        local IFS=','
        read -ra v1_node_arr <<< "$v1_nodes_raw"
        read -ra v1_type_arr <<< "$v1_types_raw"
        unset IFS

        local idx=0
        while [[ $idx -lt ${#v1_node_arr[@]} ]]; do
            local nid="${v1_node_arr[$idx]}"
            local ntype="${v1_type_arr[$idx]:-${v1_type_arr[0]:-1}}"
            if [[ ! "$nid" =~ ^[0-9]+$ ]]; then
                echo -e "${red}V1 Node ID không hợp lệ: ${nid}${plain}"
                return 1
            fi
            if ! map_node_type "$ntype"; then
                echo -e "${red}Giao thức V1 không hợp lệ: ${ntype} (hỗ trợ: 0/vless, 1/vmess, 2/trojan, 3/ss, 4/ss-plugin)${plain}"
                return 1
            fi

            write_v1_node_yaml "$v1_host" "$v1_key" "$nid" "$MAPPED_NODE_TYPE" "$MAPPED_ENABLE_VLESS" "$cert_mode" "$cert_domain" "$cf_email" "$cf_api_key"
            echo -e "${cyan}[+] Node v1 #${nid}: ${MAPPED_NODE_TYPE} (EnableVless=${MAPPED_ENABLE_VLESS}, CertMode=${cert_mode})${plain}"
            idx=$((idx + 1))
        done
    else
        local node_count
        read -rp "Số lượng Node trên Web cũ v1 cần chạy ở VPS này [mặc định 1]: " node_count
        node_count=${node_count:-1}
        if [[ ! "$node_count" =~ ^[1-9][0-9]*$ ]]; then
            echo -e "${red}Số lượng node không hợp lệ.${plain}"
            return 1
        fi

        local i=1
        local file_cert_generated=0
        while [[ $i -le $node_count ]]; do
            echo ""
            echo -e "${cyan}--- Cấu hình Node v1 #${i}/${node_count} ---${plain}"

            local node_id=""
            while [[ ! "$node_id" =~ ^[0-9]+$ ]]; do
                read -rp "Nhập Node ID #${i}: " node_id
                [[ ! "$node_id" =~ ^[0-9]+$ ]] && echo -e "${red}Node ID phải là số nguyên.${plain}"
            done

            local raw_type=""
            while true; do
                read -rp "Nhập loại Node #${i} (0: VLESS, 1: VMess, 2: Trojan, 3: Shadowsocks, 4: Shadowsocks-Plugin) [mặc định 1]: " raw_type
                raw_type=${raw_type:-1}
                if map_node_type "$raw_type"; then
                    break
                fi
                echo -e "${red}Loại node không hợp lệ. Vui lòng nhập 0, 1, 2, 3 hoặc 4.${plain}"
            done

            local cert_mode=""
            while true; do
                read -rp "Chọn CertMode cho Node #${i} (none / file / http / dns) [mặc định none cho port 80]: " cert_mode
                cert_mode=${cert_mode:-none}
                case "$cert_mode" in
                    none|file|http|dns) break ;;
                    *) echo -e "${red}Chỉ hỗ trợ: none, file, http, dns.${plain}" ;;
                esac
            done

            local cert_domain=""
            local cf_email="${CF_EMAIL:-}"
            local cf_api_key="${CF_API_KEY:-}"

            if [[ "$cert_mode" != "none" ]]; then
                read -rp "Nhập Subdomain/Domain cấp SSL cho Node #${i}: " cert_domain
                if [[ "$cert_mode" == "file" && $file_cert_generated -eq 0 ]]; then
                    if [[ ! -s "${V1_CERT_DIR}/aiko_server.cert" || ! -s "${V1_CERT_DIR}/aiko_server.key" ]]; then
                        issue_ssl_cert "$V1_CERT_DIR" "file" "${cert_domain:-example.com}" "3650" "" "" "0" || true
                    fi
                    file_cert_generated=1
                elif [[ "$cert_mode" == "dns" ]]; then
                    if [[ -z "$cf_email" ]]; then
                        read -rp "Nhập CLOUDFLARE_EMAIL: " cf_email
                    fi
                    if [[ -z "$cf_api_key" ]]; then
                        read -rp "Nhập CLOUDFLARE_API_KEY: " cf_api_key
                    fi
                fi
            fi

            write_v1_node_yaml "$v1_host" "$v1_key" "$node_id" "$MAPPED_NODE_TYPE" "$MAPPED_ENABLE_VLESS" "$cert_mode" "$cert_domain" "$cf_email" "$cf_api_key"
            i=$((i + 1))
        done
    fi

    echo -e "${cyan}[*] Đang khởi động lại ${V1_SERVICE}...${plain}"
    systemctl daemon-reload
    systemctl enable "$V1_SERVICE" >/dev/null 2>&1
    systemctl restart "$V1_SERVICE"
    sleep 2

    if [[ "$(systemctl is-active "$V1_SERVICE" 2>/dev/null)" == "active" ]]; then
        echo -e "${green}[✓] ${V1_SERVICE} đã chạy thành công!${plain}"
    else
        echo -e "${red}[!] ${V1_SERVICE} chưa khởi động được. Xem log bằng lệnh: aiko-server-v1 log${plain}"
    fi
}

show_both_status() {
    echo ""
    echo -e "${cyan}=== TRẠNG THÁI 2 BACKEND TRÊN VPS ===${plain}"

    local s3 s1
    if [[ ! -f /etc/systemd/system/Aiko-Server.service ]]; then
        s3="${red}Chưa cài đặt${plain}"
    elif [[ "$(systemctl is-active "$V3_SERVICE" 2>/dev/null)" == "active" ]]; then
        s3="${green}Đang chạy${plain}"
    else
        s3="${yellow}Đã dừng${plain}"
    fi

    if [[ ! -f "$V1_SERVICE_FILE" ]]; then
        s1="${red}Chưa cài đặt${plain}"
    elif [[ "$(systemctl is-active "$V1_SERVICE" 2>/dev/null)" == "active" ]]; then
        s1="${green}Đang chạy${plain}"
    else
        s1="${yellow}Đã dừng${plain}"
    fi

    echo -e "1. Web mới v3 (${V3_SERVICE}):    ${s3} | Config: /etc/Aiko-Server/aiko.yml | Lệnh: aiko-server"
    echo -e "2. Web cũ v1  (${V1_SERVICE}): ${s1} | Config: ${V1_CONFIG_FILE} | Lệnh: aiko-server-v1"
    echo ""
    echo -e "${cyan}--- Các cổng (Port) đang mở trên VPS ---${plain}"
    if command -v ss >/dev/null 2>&1; then
        ss -tulpn | grep -E "Aiko-Server|LISTEN" || true
    elif command -v netstat >/dev/null 2>&1; then
        netstat -tulpn | grep -E "Aiko-Server|LISTEN" || true
    fi
}

uninstall_v1() {
    read -rp "Bạn có chắc muốn gỡ ${V1_SERVICE} (Web cũ v1)? (Web mới v3 sẽ KHÔNG bị ảnh hưởng) [y/N]: " ans
    if [[ ! "$ans" =~ ^[yY]$ ]]; then
        echo "Đã hủy."
        return 0
    fi
    systemctl stop "$V1_SERVICE" 2>/dev/null
    systemctl disable "$V1_SERVICE" 2>/dev/null
    rm -f "$V1_SERVICE_FILE"
    systemctl daemon-reload
    rm -rf "$V1_BIN_DIR"
    rm -rf "$V1_CONFIG_DIR"
    rm -f "$V1_CLI_PATH"
    echo -e "${green}Đã gỡ xong ${V1_SERVICE}.${plain}"
}

install_all() {
    install_base
    install_v3_dvs || echo -e "${yellow}[!] Bước cài Web mới v3 gặp lỗi, tiếp tục cài Web cũ v1...${plain}"
    install_v1_binary || return 1
    configure_v1_nodes || return 1
    show_both_status
}

install_v1_only() {
    install_base
    install_v1_binary || return 1
    configure_v1_nodes || return 1
    show_both_status
}

show_cli_help() {
    cat <<'HELP_EOF'
Cách dùng: bash install.sh [all|v3|v1|config-v3|config-v1|status|uninstall-v1] [TÙY CHỌN]

Tùy chọn cho Web mới (v3):
  --v3-host <domain>            Domain/URL Web mới v3 (env: DVSapiHost)
  --v3-key <key>                API Key Web mới v3 (env: DVSapiKey)
  --v3-node <id[,id2]>          Node ID v3, hỗ trợ nhiều node cách dấu phẩy (env: V3_NODE_ID)
  --v3-type <proto[,proto2]>    Giao thức v3: 0/vless, 1/vmess, 2/trojan, 3/ss, 4/reality (env: V3_NODE_TYPE)
  --v3-cert-mode <mode>         Chế độ cert v3: file (mặc định, tự tạo cert), http, dns, none (env: V3_CERT_MODE)
  --v3-cert-domain <domain>     Domain cấp cert cho v3 (env: V3_CERT_DOMAIN)
  --v3-cert-expire <days>       Số ngày chứng chỉ self-signed v3, mặc định 3650 (env: V3_CERT_EXPIRE)
  --v3-reality <true|false>     Bật REALITY cho VLESS v3 (env: V3_REALITY)

Tùy chọn cho Web cũ (v1):
  --v1-host <url>               URL Web cũ v1 (env: V1_API_HOST)
  --v1-key <key>                API Key Web cũ v1 (env: V1_API_KEY)
  --v1-node <id[,id2]>          Node ID v1, hỗ trợ nhiều node cách dấu phẩy (env: V1_NODE_ID)
  --v1-type <proto[,proto2]>    Giao thức v1: 0/vless, 1/vmess, 2/trojan, 3/ss, 4/ss-plugin (env: V1_NODE_TYPE)
  --v1-cert-mode <mode>         Chế độ cert v1: none (mặc định cho port 80), file, http, dns (env: V1_CERT_MODE)
  --v1-cert-domain <domain>     Domain cấp cert cho v1 (env: V1_CERT_DOMAIN)
  --v1-cert-expire <days>       Số ngày chứng chỉ self-signed v1, mặc định 3650 (env: V1_CERT_EXPIRE)

Tùy chọn chung:
  --cf-email <email>            Cloudflare Email khi CertMode=dns (env: CF_EMAIL)
  --cf-key <api_key>            Cloudflare Global API Key khi CertMode=dns (env: CF_API_KEY)
  --repo-raw-base <url>         URL raw GitHub repo (env: REPO_RAW_BASE)
  -h, --help                    Hiển thị hướng dẫn này
HELP_EOF
}

show_menu() {
    clear
    echo -e "${green}====================================================${plain}"
    echo -e "${green}   CÀI ĐẶT GỘP AIKOPANEL V3 (MỚI) + V1 (CŨ)        ${plain}"
    echo -e "${green}====================================================${plain}"
    echo "  1. Cài gộp cả 2 (Web mới v3 + Web cũ v1)"
    echo "  2. Chỉ cài Web mới (AikoPanel v3)"
    echo "  3. Chỉ cài Web cũ (AikoPanel v1 - tách riêng service)"
    echo "  4. Cấu hình lại Node & Cert cho Web mới (v3)"
    echo "  5. Cấu hình lại Node cho Web cũ (v1)"
    echo "  6. Kiểm tra trạng thái & Port cả 2 service"
    echo "  7. Gỡ cài đặt Web cũ (v1)"
    echo "  0. Thoát"
    echo "----------------------------------------------------"
    read -rp "Nhập lựa chọn [0-7]: " menu_choice
    case "$menu_choice" in
        1) install_all ;;
        2) install_base && install_v3_dvs && show_both_status ;;
        3) install_v1_only ;;
        4) configure_v3_nodes && show_both_status ;;
        5) configure_v1_nodes && show_both_status ;;
        6) show_both_status ;;
        7) uninstall_v1 ;;
        0) exit 0 ;;
        *) echo -e "${red}Lựa chọn không hợp lệ.${plain}"; exit 1 ;;
    esac
}

ACTION=""
HAS_FLAGS=0
while [[ $# -gt 0 ]]; do
    case "$1" in
        all|v3|v1|config-v3|config-v1|status|uninstall-v1)
            ACTION="$1"
            shift
            ;;
        --v3-host)        [[ $# -lt 2 ]] && echo -e "${red}Thiếu giá trị cho $1${plain}" && exit 1; DVSapiHost="$2"; HAS_FLAGS=1; shift 2 ;;
        --v3-key)         [[ $# -lt 2 ]] && echo -e "${red}Thiếu giá trị cho $1${plain}" && exit 1; DVSapiKey="$2"; HAS_FLAGS=1; shift 2 ;;
        --v3-node)        [[ $# -lt 2 ]] && echo -e "${red}Thiếu giá trị cho $1${plain}" && exit 1; V3_NODE_ID="$2"; HAS_FLAGS=1; shift 2 ;;
        --v3-type)        [[ $# -lt 2 ]] && echo -e "${red}Thiếu giá trị cho $1${plain}" && exit 1; V3_NODE_TYPE="$2"; HAS_FLAGS=1; shift 2 ;;
        --v3-cert-mode)   [[ $# -lt 2 ]] && echo -e "${red}Thiếu giá trị cho $1${plain}" && exit 1; V3_CERT_MODE="$2"; HAS_FLAGS=1; shift 2 ;;
        --v3-cert-domain) [[ $# -lt 2 ]] && echo -e "${red}Thiếu giá trị cho $1${plain}" && exit 1; V3_CERT_DOMAIN="$2"; HAS_FLAGS=1; shift 2 ;;
        --v3-cert-expire) [[ $# -lt 2 ]] && echo -e "${red}Thiếu giá trị cho $1${plain}" && exit 1; V3_CERT_EXPIRE="$2"; HAS_FLAGS=1; shift 2 ;;
        --v3-reality)     [[ $# -lt 2 ]] && echo -e "${red}Thiếu giá trị cho $1${plain}" && exit 1; V3_REALITY="$2"; HAS_FLAGS=1; shift 2 ;;
        --v1-host)        [[ $# -lt 2 ]] && echo -e "${red}Thiếu giá trị cho $1${plain}" && exit 1; V1_API_HOST="$2"; HAS_FLAGS=1; shift 2 ;;
        --v1-key)         [[ $# -lt 2 ]] && echo -e "${red}Thiếu giá trị cho $1${plain}" && exit 1; V1_API_KEY="$2"; HAS_FLAGS=1; shift 2 ;;
        --v1-node)        [[ $# -lt 2 ]] && echo -e "${red}Thiếu giá trị cho $1${plain}" && exit 1; V1_NODE_ID="$2"; HAS_FLAGS=1; shift 2 ;;
        --v1-type)        [[ $# -lt 2 ]] && echo -e "${red}Thiếu giá trị cho $1${plain}" && exit 1; V1_NODE_TYPE="$2"; HAS_FLAGS=1; shift 2 ;;
        --v1-cert-mode)   [[ $# -lt 2 ]] && echo -e "${red}Thiếu giá trị cho $1${plain}" && exit 1; V1_CERT_MODE="$2"; HAS_FLAGS=1; shift 2 ;;
        --v1-cert-domain) [[ $# -lt 2 ]] && echo -e "${red}Thiếu giá trị cho $1${plain}" && exit 1; V1_CERT_DOMAIN="$2"; HAS_FLAGS=1; shift 2 ;;
        --v1-cert-expire) [[ $# -lt 2 ]] && echo -e "${red}Thiếu giá trị cho $1${plain}" && exit 1; V1_CERT_EXPIRE="$2"; HAS_FLAGS=1; shift 2 ;;
        --cf-email)       [[ $# -lt 2 ]] && echo -e "${red}Thiếu giá trị cho $1${plain}" && exit 1; CF_EMAIL="$2"; HAS_FLAGS=1; shift 2 ;;
        --cf-key)         [[ $# -lt 2 ]] && echo -e "${red}Thiếu giá trị cho $1${plain}" && exit 1; CF_API_KEY="$2"; HAS_FLAGS=1; shift 2 ;;
        --repo-raw-base)  [[ $# -lt 2 ]] && echo -e "${red}Thiếu giá trị cho $1${plain}" && exit 1; REPO_RAW_BASE="$2"; HAS_FLAGS=1; shift 2 ;;
        -h|--help)
            show_cli_help
            exit 0
            ;;
        *)
            echo -e "${red}Tham số không hợp lệ: $1${plain}"
            show_cli_help
            exit 1
            ;;
    esac
done

[[ $EUID -ne 0 ]] && echo -e "${red}Lỗi:${plain} Script này phải chạy với quyền root! (Hãy chạy: sudo -i)" && exit 1

detect_os_arch

if [[ -z "$ACTION" && $HAS_FLAGS -eq 1 ]]; then
    ACTION="all"
fi

if [[ -n "$ACTION" ]]; then
    case "$ACTION" in
        "all") install_all ;;
        "v3") install_base && install_v3_dvs && show_both_status ;;
        "v1") install_v1_only ;;
        "config-v3") configure_v3_nodes && show_both_status ;;
        "config-v1") configure_v1_nodes && show_both_status ;;
        "status") show_both_status ;;
        "uninstall-v1") uninstall_v1 ;;
    esac
else
    show_menu
fi
