// Auto-extracted from functions/api/[[route]].js
import { escapeHtml } from "./http.js";

export async function sendResendEmail({ env, to, subject, htmlText, attachments }) {
  const apiKey = (env.RESEND_API_KEY || "").trim();
  if (!apiKey) {
    throw new Error(
      "Serviço de e-mail não configurado no servidor. Configure a variável RESEND_API_KEY no painel da Cloudflare."
    );
  }
  const from =
    (env.RESEND_FROM_EMAIL || "").trim() ||
    "OpenMoney <seguranca@openmoney.app.br>";

  const emailPayload = {
    from,
    to: [to],
    subject,
    html: htmlText,
  };
  if (Array.isArray(attachments) && attachments.length > 0) {
    emailPayload.attachments = attachments;
  }

  const res = await fetch("https://api.resend.com/emails", {
    method: "POST",
    headers: {
      Authorization: `Bearer ${apiKey}`,
      "Content-Type": "application/json",
    },
    body: JSON.stringify(emailPayload),
  });

  if (!res.ok) {
    const errData = await res.json().catch(() => ({}));
    const msg = errData?.message || res.statusText || `HTTP ${res.status}`;
    throw new Error(`Falha no envio via Resend: ${msg}`);
  }

  return await res.json().catch(() => ({}));
}

export function buildRegistrationEmailHtml({ code, email, name }) {
  const greeting = name ? `Olá, <strong>${escapeHtml(name)}</strong>!` : `Olá!`;
  return `<!DOCTYPE html>
<html lang="pt-BR">
<head>
  <meta charset="UTF-8">
  <title>Confirmação de Cadastro - OpenMoney</title>
</head>
<body style="margin:0;padding:24px;background-color:#0b1120;font-family:-apple-system,BlinkMacSystemFont,'Segoe UI',Roboto,Helvetica,Arial,sans-serif;color:#f8fafc;">
  <table width="100%" border="0" cellspacing="0" cellpadding="0">
    <tr>
      <td align="center">
        <table width="100%" style="max-width:520px;background-color:#1e293b;border-radius:14px;border:1px solid #334155;padding:32px 28px;text-align:left;" border="0" cellspacing="0" cellpadding="0">
          <tr>
            <td align="center" style="padding-bottom:24px;">
              <h1 style="margin:0;font-size:22px;color:#38bdf8;font-weight:800;letter-spacing:-0.5px;">OpenMoney Cloud</h1>
              <p style="margin:4px 0 0;font-size:12px;color:#94a3b8;">Sincronização & Gestão Financeira Segura</p>
            </td>
          </tr>
          <tr>
            <td style="font-size:14px;line-height:1.6;color:#cbd5e1;">
              <p style="margin:0 0 14px;">${greeting}</p>
              <p style="margin:0 0 14px;">Para concluir a criação da sua conta com o e-mail <strong>${escapeHtml(email)}</strong>, informe o código de verificação abaixo no aplicativo:</p>
              <div style="background-color:#0f172a;border:1px solid #38bdf8;border-radius:10px;padding:18px;text-align:center;margin-bottom:20px;">
                <span style="font-size:32px;font-weight:800;letter-spacing:8px;color:#38bdf8;font-family:monospace;">${code}</span>
              </div>
              <p style="margin:0 0 10px;font-size:13px;color:#94a3b8;">⏱️ Este código expira em <strong>15 minutos</strong>.</p>
              <p style="margin:0;font-size:12.5px;color:#64748b;">Se você não solicitou este cadastro, nenhuma conta foi criada e você pode ignorar esta mensagem.</p>
            </td>
          </tr>
          <tr>
            <td style="padding-top:24px;border-top:1px solid #334155;font-size:11.5px;color:#64748b;text-align:center;">
              OpenMoney • Criptografia AES-256-GCM + PBKDF2 • openmoney.app.br
            </td>
          </tr>
        </table>
      </td>
    </tr>
  </table>
</body>
</html>`;
}

export function buildChangeEmailHtml({ code, currentEmail, newEmail, name }) {
  const greeting = name ? `Olá, <strong>${escapeHtml(name)}</strong>!` : `Olá!`;
  return `<!DOCTYPE html>
<html lang="pt-BR">
<head>
  <meta charset="UTF-8">
  <title>Confirmação de Novo E-mail - OpenMoney</title>
</head>
<body style="margin:0;padding:24px;background-color:#0b1120;font-family:-apple-system,BlinkMacSystemFont,'Segoe UI',Roboto,Helvetica,Arial,sans-serif;color:#f8fafc;">
  <table width="100%" border="0" cellspacing="0" cellpadding="0">
    <tr>
      <td align="center">
        <table width="100%" style="max-width:520px;background-color:#1e293b;border-radius:14px;border:1px solid #334155;padding:32px 28px;text-align:left;" border="0" cellspacing="0" cellpadding="0">
          <tr>
            <td align="center" style="padding-bottom:24px;">
              <h1 style="margin:0;font-size:22px;color:#38bdf8;font-weight:800;letter-spacing:-0.5px;">OpenMoney Cloud</h1>
              <p style="margin:4px 0 0;font-size:12px;color:#94a3b8;">Sincronização & Gestão Financeira Segura</p>
            </td>
          </tr>
          <tr>
            <td style="font-size:14px;line-height:1.6;color:#cbd5e1;">
              <p style="margin:0 0 14px;">${greeting}</p>
              <p style="margin:0 0 14px;">Recebemos uma solicitação para alterar o e-mail da sua conta de <strong>${escapeHtml(currentEmail)}</strong> para <strong>${escapeHtml(newEmail)}</strong>.</p>
              <p style="margin:0 0 20px;">Utilize o código de verificação abaixo no aplicativo para confirmar o novo endereço:</p>
              <div style="background-color:#0f172a;border:1px solid #38bdf8;border-radius:10px;padding:18px;text-align:center;margin-bottom:20px;">
                <span style="font-size:32px;font-weight:800;letter-spacing:8px;color:#38bdf8;font-family:monospace;">${code}</span>
              </div>
              <p style="margin:0 0 10px;font-size:13px;color:#94a3b8;">⏱️ Este código expira em <strong>15 minutos</strong>.</p>
              <p style="margin:0;font-size:12.5px;color:#64748b;">Se você não solicitou esta alteração, recomendamos alterar a senha da sua conta imediatamente.</p>
            </td>
          </tr>
          <tr>
            <td style="padding-top:24px;border-top:1px solid #334155;font-size:11.5px;color:#64748b;text-align:center;">
              OpenMoney • Criptografia AES-256-GCM + PBKDF2 • openmoney.app.br
            </td>
          </tr>
        </table>
      </td>
    </tr>
  </table>
</body>
</html>`;
}

export function buildAccountDeletionEmailHtml({ name, email, mode, hasBackupAttachment }) {
  const greeting = name ? `Olá, <strong>${escapeHtml(name)}</strong>!` : `Olá!`;
  const isFullAccount = mode === "full_account";
  const title = isFullAccount ? "Exclusão Definitiva da Conta" : "Exclusão da Base de Dados na Nuvem";
  return `<!DOCTYPE html>
<html lang="pt-BR">
<head>
  <meta charset="UTF-8">
  <title>${title} - OpenMoney</title>
</head>
<body style="margin:0;padding:24px;background-color:#0b1120;font-family:-apple-system,BlinkMacSystemFont,'Segoe UI',Roboto,Helvetica,Arial,sans-serif;color:#f8fafc;">
  <table width="100%" border="0" cellspacing="0" cellpadding="0">
    <tr>
      <td align="center">
        <table width="100%" style="max-width:520px;background-color:#1e293b;border-radius:14px;border:1px solid #e11d48;padding:32px 28px;text-align:left;" border="0" cellspacing="0" cellpadding="0">
          <tr>
            <td align="center" style="padding-bottom:24px;">
              <h1 style="margin:0;font-size:22px;color:#fb7185;font-weight:800;letter-spacing:-0.5px;">OpenMoney Cloud</h1>
              <p style="margin:4px 0 0;font-size:12px;color:#94a3b8;">Confirmação de Exclusão de Dados</p>
            </td>
          </tr>
          <tr>
            <td style="font-size:14px;line-height:1.6;color:#cbd5e1;">
              <p style="margin:0 0 14px;">${greeting}</p>
              <p style="margin:0 0 14px;">Confirmamos que a seguinte ação irreversível foi concluída para a conta <strong>${escapeHtml(email)}</strong>:</p>
              <div style="background-color:#4c0519;border:1px solid #f43f5e;border-radius:10px;padding:14px;margin-bottom:18px;color:#ffe4e6;font-weight:600;font-size:13.5px;">
                ⚠️ ${isFullAccount ? "Exclusão definitiva e permanente da conta, login, base e todos os backups da nuvem." : "Exclusão permanente de todos os lançamentos e backups da nuvem (conta reiniciada com base limpa)."}
              </div>
              ${hasBackupAttachment ? `
              <p style="margin:0 0 12px;"><strong>Cópia de Segurança em Anexo:</strong></p>
              <p style="margin:0 0 12px;">Para sua total proteção e para que você não perca seu histórico financeiro, anexamos a este e-mail o arquivo compactado <strong>openmoney-backup-pre-exclusao.zip</strong> contendo toda a sua base em formato <code>openmoney.json</code> imediatamente antes da exclusão.</p>
              <p style="margin:0 0 14px;font-size:12px;color:#94a3b8;">Você pode descompactar e abrir esse arquivo localmente no aplicativo OpenMoney sempre que desejar.</p>
              ` : `
              <p style="margin:0 0 14px;font-size:12px;color:#94a3b8;">Não havia dados armazenados para anexar cópia de segurança.</p>
              `}
              <p style="margin:18px 0 0;font-size:11px;color:#64748b;">Ação solicitada pelo usuário e confirmada via aplicativo OpenMoney.</p>
            </td>
          </tr>
          <tr>
            <td style="padding-top:24px;border-top:1px solid #334155;font-size:11.5px;color:#64748b;text-align:center;">
              OpenMoney • Segurança e Privacidade Financeira • openmoney.app.br
            </td>
          </tr>
        </table>
      </td>
    </tr>
  </table>
</body>
</html>`;
}

export function buildPasswordResetEmailHtml({ code, email, name }) {
  const greeting = name ? `Olá, <strong>${escapeHtml(name)}</strong>!` : `Olá!`;
  return `<!DOCTYPE html>
<html lang="pt-BR">
<head>
  <meta charset="UTF-8">
  <title>Recuperação de Senha - OpenMoney</title>
</head>
<body style="margin:0;padding:24px;background-color:#0b1120;font-family:-apple-system,BlinkMacSystemFont,'Segoe UI',Roboto,Helvetica,Arial,sans-serif;color:#f8fafc;">
  <table width="100%" border="0" cellspacing="0" cellpadding="0">
    <tr>
      <td align="center">
        <table width="100%" style="max-width:520px;background-color:#1e293b;border-radius:14px;border:1px solid #334155;padding:32px 28px;text-align:left;" border="0" cellspacing="0" cellpadding="0">
          <tr>
            <td align="center" style="padding-bottom:24px;">
              <h1 style="margin:0;font-size:22px;color:#38bdf8;font-weight:800;letter-spacing:-0.5px;">OpenMoney Cloud</h1>
              <p style="margin:4px 0 0;font-size:12px;color:#94a3b8;">Sincronização & Gestão Financeira Segura</p>
            </td>
          </tr>
          <tr>
            <td style="font-size:14px;line-height:1.6;color:#cbd5e1;">
              <p style="margin:0 0 14px;">${greeting}</p>
              <p style="margin:0 0 14px;">Recebemos uma solicitação para redefinir a senha da sua conta <strong>${escapeHtml(email)}</strong>.</p>
              <p style="margin:0 0 20px;">Utilize o código de verificação abaixo no aplicativo para criar sua nova senha:</p>
              <div style="background-color:#0f172a;border:1px solid #38bdf8;border-radius:10px;padding:18px;text-align:center;margin-bottom:20px;">
                <span style="font-size:32px;font-weight:800;letter-spacing:8px;color:#38bdf8;font-family:monospace;">${code}</span>
              </div>
              <p style="margin:0 0 10px;font-size:13px;color:#94a3b8;">⏱️ Este código expira em <strong>15 minutos</strong>.</p>
              <p style="margin:0;font-size:12.5px;color:#64748b;">Se você não solicitou a recuperação, nenhuma alteração foi realizada e você pode ignorar este e-mail com segurança.</p>
            </td>
          </tr>
          <tr>
            <td style="padding-top:24px;border-top:1px solid #334155;font-size:11.5px;color:#64748b;text-align:center;">
              OpenMoney • Criptografia AES-256-GCM + PBKDF2 • openmoney.app.br
            </td>
          </tr>
        </table>
      </td>
    </tr>
  </table>
</body>
</html>`;
}

// Deriva uma chave AES-256-GCM exclusiva para o user_id usando HKDF-SHA256
