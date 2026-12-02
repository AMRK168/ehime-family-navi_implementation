export const TENANT_LABELS: Record<string, string> = {
  tenant_ehime: '愛媛県',
  tenant_matsuyama: '松山市',
  tenant_imabari: '今治市',
  tenant_niihama: '新居浜市',
  tenant_saijo: '西条市',
  tenant_uwajima: '宇和島市',
  tenant_ozu: '大洲市',
  tenant_iyo: '伊予市',
  tenant_shikokuchuo: '四国中央市',
  tenant_toon: '東温市',
  tenant_seiyo: '西予市',
  tenant_kamijima: '上島町',
  tenant_kumakogen: '久万高原町',
  tenant_matsuno: '松野町',
  tenant_kihoku: '鬼北町',
  tenant_ainan: '愛南町',
  tenant_uchiko: '内子町',
  tenant_ikata: '伊方町',
  tenant_masaki: '松前町',
  tenant_tobe: '砥部町',
};

export function getTenantLabel(tenantId: string): string {
  return TENANT_LABELS[tenantId] || tenantId;
}

export function getAllTenantIds(): string[] {
  return Object.keys(TENANT_LABELS);
}
