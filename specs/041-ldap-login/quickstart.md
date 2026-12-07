# Quickstart: bật đăng nhập LDAP

## Active Directory

```env
APP_AUTH_LDAP_ENABLED=true
APP_AUTH_LDAP_URL=ldaps://dc01.congty.local:636
APP_AUTH_LDAP_BIND_DN=CN=svc-chat,OU=Service Accounts,DC=congty,DC=local
APP_AUTH_LDAP_BIND_PASSWORD=<mật khẩu tài khoản dịch vụ>
APP_AUTH_LDAP_USER_SEARCH_BASE=OU=Staff,DC=congty,DC=local
APP_AUTH_LDAP_USER_SEARCH_FILTER=(&(objectClass=user)(sAMAccountName={0}))
# tuỳ chọn: chỉ nhóm này được dùng chat
APP_AUTH_LDAP_ALLOWED_GROUP_DN=CN=Chat Users,OU=Groups,DC=congty,DC=local
```

## OpenLDAP

```env
APP_AUTH_LDAP_ENABLED=true
APP_AUTH_LDAP_URL=ldap://ldap.congty.local:389
APP_AUTH_LDAP_START_TLS=true
APP_AUTH_LDAP_BIND_DN=cn=svc-chat,dc=congty,dc=local
APP_AUTH_LDAP_BIND_PASSWORD=<mật khẩu>
APP_AUTH_LDAP_USER_SEARCH_BASE=ou=people,dc=congty,dc=local
APP_AUTH_LDAP_USER_SEARCH_FILTER=(uid={0})
APP_AUTH_LDAP_DISPLAY_NAME_ATTRIBUTE=cn
```

Chứng chỉ LDAPS tự ký phải được import vào truststore Java của backend.

## Kiểm tra thủ công

1. Khởi động lại backend.
2. Đăng nhập app bằng một tài khoản domain → vào được, hồ sơ có tên/email từ danh bạ.
3. Đăng nhập `admin` bằng mật khẩu nội bộ → vẫn vào được.
4. Tắt máy chủ LDAP (hoặc đổi URL sai) → tài khoản domain thấy "Không kết nối được máy chủ xác thực của công ty"; `admin` vẫn vào.
5. Với tài khoản domain: menu cá nhân không có "Đổi mật khẩu"; màn quản trị hiện nhãn "LDAP", không có "Đặt lại mật khẩu".

## Test tự động

```bash
cd chat-backend && ./mvnw test -Dtest='LdapAuthenticatorTest,LdapLoginIT'
cd chat_frontend && flutter test test/data/models test/core/errors
```
