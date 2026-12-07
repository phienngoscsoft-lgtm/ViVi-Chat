package com.example.chat.auth.ldap;

import com.unboundid.ldap.sdk.DN;
import com.unboundid.ldap.sdk.ExtendedResult;
import com.unboundid.ldap.sdk.Filter;
import com.unboundid.ldap.sdk.LDAPConnection;
import com.unboundid.ldap.sdk.LDAPConnectionOptions;
import com.unboundid.ldap.sdk.LDAPException;
import com.unboundid.ldap.sdk.LDAPSearchException;
import com.unboundid.ldap.sdk.LDAPURL;
import com.unboundid.ldap.sdk.ResultCode;
import com.unboundid.ldap.sdk.SearchRequest;
import com.unboundid.ldap.sdk.SearchResultEntry;
import com.unboundid.ldap.sdk.SearchScope;
import com.unboundid.ldap.sdk.extensions.StartTLSExtendedRequest;
import com.unboundid.util.ssl.HostNameSSLSocketVerifier;
import com.unboundid.util.ssl.JVMDefaultTrustManager;
import com.unboundid.util.ssl.SSLUtil;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.stereotype.Component;

import java.security.GeneralSecurityException;
import java.util.List;
import java.util.Set;

/**
 * Xác thực tên + mật khẩu với danh bạ công ty theo kiểu search-then-bind.
 *
 * <p>Mỗi lượt mở một kết nối riêng (đăng nhập không phải đường nóng nên không cần pool),
 * bind bằng tài khoản dịch vụ để tìm người dùng, rồi bind lại bằng DN của họ với mật
 * khẩu họ gõ. Không bao giờ ghi mật khẩu hay tên đăng nhập vào log.
 */
@Component
public class LdapAuthenticator {

    private static final Logger log = LoggerFactory.getLogger(LdapAuthenticator.class);

    private static final String LDAPS_SCHEME = "ldaps";

    /** Hỏi tối đa 2 kết quả: đủ để phát hiện tên đăng nhập khớp nhiều người. */
    private static final int AMBIGUITY_PROBE_SIZE = 2;

    /** Mã bind cho biết người dùng không đăng nhập được — lỗi của họ, không phải của hạ tầng. */
    private static final Set<ResultCode> USER_BIND_REJECTIONS = Set.of(
            ResultCode.INVALID_CREDENTIALS,
            ResultCode.INAPPROPRIATE_AUTHENTICATION,
            ResultCode.UNWILLING_TO_PERFORM,
            ResultCode.INSUFFICIENT_ACCESS_RIGHTS);

    private final LdapProperties props;

    public LdapAuthenticator(LdapProperties props) {
        this.props = props;
    }

    public LdapAuthResult authenticate(String username, String password) {
        // RFC 4513 §5.1.2: bind với mật khẩu rỗng là "unauthenticated bind" và nhiều
        // máy chủ trả thành công — phải chặn trước khi chạm tới danh bạ.
        if (username == null || username.isBlank() || password == null || password.isEmpty()) {
            return new LdapAuthResult.InvalidCredentials();
        }
        try (LDAPConnection connection = openConnection()) {
            bindServiceAccount(connection);
            SearchResultEntry entry = findUniqueUser(connection, username);
            if (entry == null || !bindAsUser(connection, entry.getDN(), password)) {
                return new LdapAuthResult.InvalidCredentials();
            }
            if (props.restrictsToGroup() && !isMemberOfAllowedGroup(entry)) {
                return new LdapAuthResult.NotInAllowedGroup();
            }
            return new LdapAuthResult.Authenticated(toIdentity(entry));
        } catch (LDAPException e) {
            log.warn("Không xác thực được qua LDAP {}: resultCode={} ({})",
                    props.url(), e.getResultCode(), e.getDiagnosticMessage());
            return new LdapAuthResult.Unavailable();
        }
    }

    private LDAPConnection openConnection() throws LDAPException {
        var url = new LDAPURL(props.url());
        var options = new LDAPConnectionOptions();
        options.setConnectTimeoutMillis(Math.toIntExact(props.connectTimeout().toMillis()));
        options.setResponseTimeoutMillis(props.readTimeout().toMillis());
        options.setSSLSocketVerifier(new HostNameSSLSocketVerifier(true));

        SSLUtil sslUtil = new SSLUtil(JVMDefaultTrustManager.getInstance());
        if (LDAPS_SCHEME.equalsIgnoreCase(url.getScheme())) {
            var connection = new LDAPConnection(sslSocketFactory(sslUtil), options);
            connection.connect(url.getHost(), url.getPort());
            return connection;
        }
        var connection = new LDAPConnection(options, url.getHost(), url.getPort());
        if (props.startTls()) {
            upgradeToTls(connection, sslUtil);
        }
        return connection;
    }

    private static javax.net.ssl.SSLSocketFactory sslSocketFactory(SSLUtil sslUtil) throws LDAPException {
        try {
            return sslUtil.createSSLSocketFactory();
        } catch (GeneralSecurityException e) {
            throw new LDAPException(ResultCode.LOCAL_ERROR, "Không tạo được kết nối TLS", e);
        }
    }

    private static void upgradeToTls(LDAPConnection connection, SSLUtil sslUtil) throws LDAPException {
        try {
            ExtendedResult result = connection.processExtendedOperation(
                    new StartTLSExtendedRequest(sslUtil.createSSLContext()));
            if (result.getResultCode() != ResultCode.SUCCESS) {
                connection.close();
                throw new LDAPException(result.getResultCode(), "StartTLS bị máy chủ từ chối");
            }
        } catch (GeneralSecurityException e) {
            connection.close();
            throw new LDAPException(ResultCode.LOCAL_ERROR, "Không tạo được kết nối TLS", e);
        }
    }

    /** Tài khoản dịch vụ bị từ chối là lỗi cấu hình → ném ra để thành {@code Unavailable}. */
    private void bindServiceAccount(LDAPConnection connection) throws LDAPException {
        if (props.bindDn() == null || props.bindDn().isBlank()) {
            return; // danh bạ cho phép tìm kiếm ẩn danh
        }
        connection.bind(props.bindDn(), props.bindPassword());
    }

    /** @return entry duy nhất khớp tên đăng nhập, hoặc {@code null} khi không có / có nhiều hơn một. */
    private SearchResultEntry findUniqueUser(LDAPConnection connection, String username) throws LDAPException {
        var request = new SearchRequest(
                props.userSearchBase(),
                SearchScope.SUB,
                Filter.create(props.searchFilterFor(Filter.encodeValue(username))),
                props.displayNameAttribute(),
                props.emailAttribute(),
                props.departmentAttribute(),
                props.jobTitleAttribute(),
                props.groupMembershipAttribute());
        request.setSizeLimit(AMBIGUITY_PROBE_SIZE);
        List<SearchResultEntry> entries;
        try {
            entries = connection.search(request).getSearchEntries();
        } catch (LDAPSearchException e) {
            if (e.getResultCode() == ResultCode.SIZE_LIMIT_EXCEEDED) {
                return null;
            }
            throw e;
        }
        return entries.size() == 1 ? entries.get(0) : null;
    }

    private static boolean bindAsUser(LDAPConnection connection, String userDn, String password)
            throws LDAPException {
        try {
            connection.bind(userDn, password);
            return true;
        } catch (LDAPException e) {
            if (USER_BIND_REJECTIONS.contains(e.getResultCode())) {
                return false;
            }
            throw e;
        }
    }

    private boolean isMemberOfAllowedGroup(SearchResultEntry entry) throws LDAPException {
        var allowedGroup = new DN(props.allowedGroupDn());
        String[] groups = entry.getAttributeValues(props.groupMembershipAttribute());
        if (groups == null) {
            return false;
        }
        for (String group : groups) {
            if (DN.isValidDN(group) && new DN(group).equals(allowedGroup)) {
                return true;
            }
        }
        return false;
    }

    private LdapIdentity toIdentity(SearchResultEntry entry) {
        return new LdapIdentity(
                entry.getDN(),
                attributeOrNull(entry, props.displayNameAttribute()),
                attributeOrNull(entry, props.emailAttribute()),
                attributeOrNull(entry, props.departmentAttribute()),
                attributeOrNull(entry, props.jobTitleAttribute()));
    }

    private static String attributeOrNull(SearchResultEntry entry, String attribute) {
        String value = entry.getAttributeValue(attribute);
        return value == null || value.isBlank() ? null : value.trim();
    }
}
