/* إعدادات الإنتاج. المفتاح العام (publishable) مصمَّم ليكون علنيًا؛
   الحماية الفعلية في صلاحيات القاعدة (RLS). لا تضع هنا أبدًا مفتاح service_role أو sb_secret أو كلمة مرور القاعدة. */
window.MIRKAZ_CONFIG = {
  env: 'production',
  supabaseUrl: 'https://slenthlycgxfwnblbafy.supabase.co',
  supabasePublishableKey: 'sb_publishable_df8xQO_oMcAupUbUFV8-LA_5Q0fG5Lp',
  supportWhatsapp: '96877058066'   // رقم واتساب الدعم بصيغة 968XXXXXXXX، يظهر زر «واتساب الدعم» عند تعبئته
};
