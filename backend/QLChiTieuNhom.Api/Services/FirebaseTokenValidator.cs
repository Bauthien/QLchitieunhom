using System.IdentityModel.Tokens.Jwt;
using System.Text.Json;
using Microsoft.IdentityModel.Protocols;
using Microsoft.IdentityModel.Protocols.OpenIdConnect;
using Microsoft.IdentityModel.Tokens;

namespace QLChiTieuNhom.Api.Services;

/// <summary>Thông tin lấy được từ Firebase ID token.</summary>
/// <param name="Provider">Nhà cung cấp đăng nhập: "google.com" hoặc "facebook.com".</param>
public record FirebaseUserInfo(string Uid, string? Email, string Name, string? Picture, string Provider);

/// <summary>
/// Kiểm tra ID token do Firebase Auth cấp sau khi người dùng đăng nhập Google / Facebook trên app.
/// Token được ký bởi Google; ta xác minh chữ ký, issuer và audience = Firebase projectId,
/// rồi đọc claim firebase.sign_in_provider để biết người dùng đăng nhập bằng gì.
/// </summary>
public class FirebaseTokenValidator
{
    private readonly string _projectId;
    private readonly ConfigurationManager<OpenIdConnectConfiguration> _oidc;

    public FirebaseTokenValidator(IConfiguration config)
    {
        _projectId = config["Firebase:ProjectId"]!;
        _oidc = new ConfigurationManager<OpenIdConnectConfiguration>(
            $"https://securetoken.google.com/{_projectId}/.well-known/openid-configuration",
            new OpenIdConnectConfigurationRetriever());
    }

    public async Task<FirebaseUserInfo> ValidateAsync(string idToken)
    {
        var oidc = await _oidc.GetConfigurationAsync(CancellationToken.None);
        var handler = new JwtSecurityTokenHandler { MapInboundClaims = false };
        var principal = handler.ValidateToken(idToken, new TokenValidationParameters
        {
            ValidIssuer = $"https://securetoken.google.com/{_projectId}",
            ValidAudience = _projectId,
            IssuerSigningKeys = oidc.SigningKeys,
        }, out _);

        var uid = principal.FindFirst("sub")?.Value ?? throw new SecurityTokenException("Token không có uid");
        var email = principal.FindFirst("email")?.Value;
        var name = principal.FindFirst("name")?.Value ?? email?.Split('@')[0] ?? "Người dùng";

        // Claim "firebase" là JSON: { "sign_in_provider": "facebook.com", "identities": {...} }
        var provider = "";
        var firebaseClaim = principal.FindFirst("firebase")?.Value;
        if (firebaseClaim != null)
        {
            using var doc = JsonDocument.Parse(firebaseClaim);
            if (doc.RootElement.TryGetProperty("sign_in_provider", out var p)) provider = p.GetString() ?? "";
        }
        return new FirebaseUserInfo(uid, email, name, principal.FindFirst("picture")?.Value, provider);
    }
}
