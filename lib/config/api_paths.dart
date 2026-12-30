class ApiPaths {
  static const login = '/auth/login';
  static const refresh = '/auth/refresh';
  static const logout = '/auth/logout';
  static const logoutAll = '/auth/logout-all';
  static const me = '/users/me';
  static const updateMe = '/users/me'; // PUT sama path /users/me
  // (opsional) watchlist:
  static const myWatchlist = '/users/me/watchlist';
  static String deleteWatch(String ticker) => '/users/me/watchlist/$ticker';
  static const register = '/auth/register';
  static const authCheck = '/auth/check';

  // contoh market:
  static const market = '/market'; // GET list
  static const marketTop = '/market/top';
  static String stockDetail(String ticker) => '/stocks/$ticker';

  //vbl
  static const vblPlaylists = '/vbl/playlists';
  static const vblVideos = '/vbl/videos';
  static const vblProgress = '/vbl/progress';

  // journals
  static const journals = '/journals';
  static String journalDetail(String id) => '/journals/$id';
  static String journalPreview(String id) => '/journals/$id/preview';
  static String journalAccess(String id) => '/journals/$id/access';

  static const communityLink = '/community/link';
  static const communityTelegramStart = '/community/telegram/start';

  static const search = '/search';

  // berita terbaru untuk semua user (tanpa AI)
  static const news = '/news';

  // screening berita oleh AI (khusus superadmin)
  static const screening = '/ai/screening';
  static String screeningDetail(String id) => '/ai/screening/$id';
  static String screeningSave(String id) => '/ai/screening/$id/save';

  // chat AI dengan MCP Invezgo (khusus superadmin)
  static const aiChat = '/ai/chat';
  static String aiChatDetail(String id) => '/ai/chat/$id';
  static String aiChatMessages(String id) => '/ai/chat/$id/messages';
  static String aiChatSaveProposal(String turnId, int index) =>
      '/ai/chat/turns/$turnId/proposals/$index/save';
}
