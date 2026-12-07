package com.example.chat.auth.ldap;

import com.unboundid.ldap.listener.InMemoryDirectoryServer;
import com.unboundid.ldap.listener.InMemoryDirectoryServerConfig;
import com.unboundid.ldap.listener.InMemoryListenerConfig;
import com.unboundid.ldap.sdk.LDAPException;
import com.unboundid.ldif.LDIFException;

import java.io.IOException;
import java.net.ServerSocket;
import java.time.Duration;

/**
 * Danh bạ công ty giả lập trong bộ nhớ cho test feature 041.
 *
 * <p>Cổng cố định chọn lúc khởi tạo để dừng rồi bật lại vẫn đúng địa chỉ — test
 * "máy chủ LDAP sập" cần điều đó.
 *
 * <pre>
 * dc=congty,dc=local
 * ├── ou=people
 * │   ├── uid=alice      (thuộc nhóm chat-users, đủ hồ sơ)
 * │   ├── uid=bob        (KHÔNG thuộc nhóm)
 * │   ├── uid=noname     (thuộc nhóm, thiếu displayName)
 * │   └── uid=admin      (trùng tên tài khoản quản trị nội bộ)
 * ├── ou=branch           (hai người cùng uid=dup ở hai nhánh)
 * └── ou=groups / cn=chat-users
 * </pre>
 */
final class LdapTestDirectory {

    static final String BASE_DN = "dc=congty,dc=local";
    static final String PEOPLE_BASE = BASE_DN;
    static final String SERVICE_DN = "cn=svc-chat," + BASE_DN;
    static final String SERVICE_PASSWORD = "svc-secret";
    static final String ALLOWED_GROUP_DN = "cn=chat-users,ou=groups," + BASE_DN;

    static final String ALICE_PASSWORD = "alice-domain-pass";
    static final String BOB_PASSWORD = "bob-domain-pass";
    static final String NONAME_PASSWORD = "noname-domain-pass";
    static final String DIRECTORY_ADMIN_PASSWORD = "admin-in-directory";

    private final InMemoryDirectoryServer server;
    private final int port;

    LdapTestDirectory() {
        try {
            this.port = freePort();
            var config = new InMemoryDirectoryServerConfig(BASE_DN);
            config.addAdditionalBindCredentials(SERVICE_DN, SERVICE_PASSWORD);
            config.setListenerConfigs(InMemoryListenerConfig.createLDAPConfig("default", port));
            // Tắt kiểm tra schema để dùng thuộc tính kiểu AD (department, memberOf) mà không khai báo.
            config.setSchema(null);
            this.server = new InMemoryDirectoryServer(config);
            seed();
        } catch (LDAPException | LDIFException | IOException e) {
            throw new IllegalStateException("Không dựng được danh bạ LDAP giả lập", e);
        }
    }

    void start() {
        try {
            server.startListening();
        } catch (LDAPException e) {
            throw new IllegalStateException(e);
        }
    }

    void stop() {
        server.shutDown(true);
    }

    String url() {
        return "ldap://127.0.0.1:" + port;
    }

    /** Cấu hình bật LDAP trỏ vào danh bạ này; {@code allowedGroupDn} có thể null. */
    LdapProperties properties(String allowedGroupDn) {
        return properties(url(), SERVICE_PASSWORD, allowedGroupDn);
    }

    LdapProperties properties(String url, String servicePassword, String allowedGroupDn) {
        return new LdapProperties(true, url, false, SERVICE_DN, servicePassword,
                PEOPLE_BASE, "(uid={0})", null, null, null, null, null,
                allowedGroupDn, Duration.ofSeconds(2), Duration.ofSeconds(2));
    }

    private void seed() throws LDAPException, LDIFException {
        server.add("dn: " + BASE_DN, "objectClass: domain", "dc: congty");
        server.add("dn: ou=people," + BASE_DN, "objectClass: organizationalUnit", "ou: people");
        server.add("dn: ou=branch," + BASE_DN, "objectClass: organizationalUnit", "ou: branch");
        server.add("dn: ou=groups," + BASE_DN, "objectClass: organizationalUnit", "ou: groups");
        server.add("dn: " + ALLOWED_GROUP_DN, "objectClass: groupOfNames", "cn: chat-users",
                "member: uid=alice,ou=people," + BASE_DN);

        server.add("dn: uid=alice,ou=people," + BASE_DN,
                "objectClass: inetOrgPerson", "uid: alice", "cn: Alice", "sn: Nguyen",
                "displayName: Alice Nguyễn", "mail: alice@congty.local",
                "department: Phòng Kế toán", "title: Kế toán trưởng",
                "memberOf: " + ALLOWED_GROUP_DN,
                "userPassword: " + ALICE_PASSWORD);
        server.add("dn: uid=bob,ou=people," + BASE_DN,
                "objectClass: inetOrgPerson", "uid: bob", "cn: Bob", "sn: Tran",
                "displayName: Bob Trần", "userPassword: " + BOB_PASSWORD);
        server.add("dn: uid=noname,ou=people," + BASE_DN,
                "objectClass: inetOrgPerson", "uid: noname", "cn: noname", "sn: x",
                "memberOf: " + ALLOWED_GROUP_DN,
                "userPassword: " + NONAME_PASSWORD);
        server.add("dn: uid=admin,ou=people," + BASE_DN,
                "objectClass: inetOrgPerson", "uid: admin", "cn: admin", "sn: x",
                "memberOf: " + ALLOWED_GROUP_DN,
                "userPassword: " + DIRECTORY_ADMIN_PASSWORD);
        server.add("dn: uid=dup,ou=people," + BASE_DN,
                "objectClass: inetOrgPerson", "uid: dup", "cn: dup1", "sn: x", "userPassword: dup-pass");
        server.add("dn: uid=dup,ou=branch," + BASE_DN,
                "objectClass: inetOrgPerson", "uid: dup", "cn: dup2", "sn: x", "userPassword: dup-pass");
    }

    private static int freePort() throws IOException {
        try (var socket = new ServerSocket(0)) {
            return socket.getLocalPort();
        }
    }
}
