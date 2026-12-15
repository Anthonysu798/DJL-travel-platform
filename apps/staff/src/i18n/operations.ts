import type { Locale, Messages } from "../../../../packages/i18n/translate";

// The same English noun can mean a person in the console and a destination in traveler navigation.
const terms: Record<string, readonly [string,string,string,string]> = {
  Support: ["客服","客服","Assistance","Soporte"],
  "Risk analyst": ["风控分析师","風控分析師","Analyste des risques","Analista de riesgos"],
  Finance: ["财务","財務","Finances","Finanzas"],
  Manager: ["主管","主管","Responsable","Responsable"],
  Auditor: ["审计员","稽核員","Auditeur","Auditor"],
  Admin: ["管理员","管理員","Administrateur","Administrador"],
  Unassigned: ["未分配","未分配","Non attribué","Sin asignar"],
  Active: ["已启用","已啟用","Actif","Activo"],
  Suspended: ["已暂停","已停用","Suspendu","Suspendido"],
  "Team events": ["团队事件","團隊事件","Événements de l’équipe","Eventos del equipo"],
  "Assigned reviews": ["分配给我的审核","分配給我的審核","Examens attribués","Revisiones asignadas"],
  "Visible cases": ["可查看的工单","可檢視的案件","Dossiers accessibles","Casos visibles"],
  "Staff account": ["员工账户","員工帳戶","Compte du personnel","Cuenta del personal"],
  "Exact reference": ["完整参考编号","完整參考編號","Référence exacte","Referencia exacta"],
  "Record details": ["记录详情","紀錄詳情","Détails du dossier","Detalles del registro"],
  "Available actions": ["可用操作","可用操作","Actions possibles","Acciones disponibles"],
  "Workspace unavailable": ["此工作台不可用","此工作區無法使用","Espace indisponible","Área no disponible"],
  "Signed out after 15 minutes of inactivity.": ["闲置 15 分钟后自动退出。","閒置 15 分鐘後自動登出。","Déconnexion après 15 minutes d’inactivité.","La sesión se cierra tras 15 minutos de inactividad."],
  "Open workspace": ["打开工作台","開啟工作區","Ouverture de l’espace","Abrir área de trabajo"],
  "Session open": ["会话已开启","工作階段已開啟","Ouverture de session","Inicio de sesión"],
  "Passkey enroll": ["注册通行密钥","註冊通行金鑰","Enregistrement d’une clé d’accès","Registro de llave de acceso"],
  "Allow": ["允许","允許","Autorisé","Permitido"],
  "Deny": ["拒绝","拒絕","Refusé","Denegado"]
};
export function operations(locale:Locale): Messages {
  if(locale==="en") return {};
  const column={"zh-Hans":0,"zh-Hant":1,fr:2,es:3}[locale];
  return Object.fromEntries(Object.entries(terms).map(([key,row])=>[key,row[column]]));
}
