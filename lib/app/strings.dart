import 'package:flutter/widgets.dart';

/// The archive does not include generated localizations or a pubspec. Keep UI
/// copy here and leave file tags, playlist names, and other user text untouched.
class AuralisLanguage extends InheritedWidget {
  const AuralisLanguage({
    required this.persian,
    required super.child,
    super.key,
  });
  final bool persian;

  static bool of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AuralisLanguage>()?.persian ??
      false;

  @override
  bool updateShouldNotify(AuralisLanguage oldWidget) =>
      persian != oldWidget.persian;
}

extension AuralisCopy on BuildContext {
  bool get persian => AuralisLanguage.of(this);
  String t(String key) => persian ? (_fa[key] ?? key) : key;
  String digits(Object value) {
    final text = '$value';
    return persian
        ? text.replaceAllMapped(RegExp('[0-9]'), (match) {
            return '۰۱۲۳۴۵۶۷۸۹'[int.parse(match[0]!)];
          })
        : text;
  }

  String count(int n, String unit) => '${digits(n)} ${t(unit)}';

  String time(Duration value) {
    final minutes = value.inMinutes.remainder(60).toString();
    final seconds = value.inSeconds.remainder(60).toString().padLeft(2, '0');
    return digits(
      value.inHours == 0
          ? '$minutes:$seconds'
          : '${value.inHours}:${minutes.padLeft(2, '0')}:$seconds',
    );
  }

  String artist(String? value) =>
      value == null || value == 'Unknown artist' ? t('Unknown artist') : value;
  String album(String? value) =>
      value == null || value == 'Unknown album' ? t('Unknown album') : value;
}

const _fa = <String, String>{
  'Device discovery': 'یافتن موسیقی دستگاه',
  'Manual import': 'ورود دستی',
  'The scan could not finish. Try again.':
      'جست‌وجو کامل نشد. دوباره تلاش کنید.',
  'Device library indexed': 'کتابخانهٔ دستگاه ثبت شد',
  'Ready for the first scan': 'آمادهٔ نخستین جست‌وجو',
  'Audio access is off. You can still import files below.':
      'دسترسی به صوت غیرفعال است. همچنان می‌توانید فایل‌ها را دستی وارد کنید.',
  'Device scanning is not available here. You can still import manually below.': 'جست‌وجوی دستگاه در دسترس نیست. همچنان می‌توانید فایل‌ها را دستی وارد کنید.',
  'Allow audio access to find music in Android’s media library.':
      'برای یافتن موسیقی در کتابخانهٔ اندروید، اجازهٔ دسترسی به صوت را بدهید.',
  'Scanning device library…': 'در حال جست‌وجوی کتابخانهٔ دستگاه…',
  'Records checked': 'موارد بررسی‌شده',
  'Indexed': 'ثبت‌شده',
  'New tracks': 'آهنگ‌های تازه',
  'Retry scan': 'جست‌وجوی دوباره',
  'Find music': 'یافتن موسیقی',
  'Open Android settings': 'باز کردن تنظیمات اندروید',
  'Allow audio access': 'اجازهٔ دسترسی به صوت',
  'Glass blur': 'محوشدگی شیشه‌ای',
  'Turn off backdrop blur for a lighter interface.':
      'برای سبک‌تر شدن رابط، محوشدگی پس‌زمینه را خاموش کنید.',
  'Graphics mode': 'حالت گرافیکی',
  'Lite': 'سبک',
  'No real-time blur. All animations stay enabled.':
      'بدون محوشدگی زنده؛ همهٔ انیمیشن‌ها فعال می‌مانند.',
  'Medium': 'متوسط',
  'Blur on the dock and mini-player only.':
      'محوشدگی فقط برای داک و مینی‌پلیر فعال است.',
  'Liquid Glass': 'لیکوئید گلس',
  'Frosted glass across the interface, tuned for powerful phones.':
      'شیشهٔ مات در سراسر برنامه، بهینه برای گوشی‌های قدرتمند.',
  'A crisp, lightweight look with smooth interactions.':
      'ظاهر سبک و شفاف، با تعامل‌های روان.',
  'Gentle blur on the Dock and MiniPlayer only.':
      'محو‌شدگی ملایم فقط روی داک و مینی‌پلیر.',
  'Translucent glass, soft reflections, and depth throughout.':
      'شیشهٔ نیمه‌شفاف با بازتاب‌های ملایم و عمق در سراسر برنامه.',
  'No matching tags were found in your music.':
      'برچسب مرتبطی در موسیقی شما پیدا نشد.',
  'Unknown folder': 'پوشهٔ ناشناس',
  'Start listening': 'شروع شنیدن',
  'Discover device music or choose files and folders to build your library.': 'موسیقی دستگاه را پیدا کنید یا برای ساخت کتابخانه، فایل‌ها و پوشه‌ها را انتخاب کنید.',
  'Auralis': 'آرالیس',
  'Home': 'خانه',
  'Library': 'کتابخانه',
  'Search': 'جست‌وجو',
  'Playlists': 'فهرست‌ها',
  'Settings': 'تنظیمات',
  'Good morning': 'صبح بخیر',
  'Good afternoon': 'روز بخیر',
  'Good evening': 'عصر بخیر',
  'Late-night listening?': 'نیمه‌شب وقت موسیقیه؟',
  'Night owl mode?': 'شب‌زنده‌داری با موسیقی؟',
  'Your music, on your terms.': 'موسیقی شما، به انتخاب شما.',
  'Recently played': 'پخش‌های اخیر',
  'Recently added': 'تازه‌افزوده‌ها',
  'Quick access': 'دسترسی سریع',
  'Favorites': 'علاقه‌مندی‌ها',
  'Most played': 'بیشترین پخش',
  'See all': 'مشاهده همه',
  'Your library is waiting': 'کتابخانهٔ شما منتظر است',
  'Choose audio files or a folder on this device to start your collection.': 'برای ساخت مجموعه، فایل‌های صوتی یا پوشه‌ای را از این دستگاه انتخاب کنید.',
  'Songs': 'آهنگ‌ها',
  'Albums': 'آلبوم‌ها',
  'Artists': 'هنرمندان',
  'Album artists': 'هنرمندان آلبوم',
  'Genres': 'سبک‌ها',
  'Folders': 'پوشه‌ها',
  'tracks': 'آهنگ',
  'track': 'آهنگ',
  'play': 'بار پخش',
  'plays': 'بار پخش',
  'Unknown artist': 'هنرمند ناشناس',
  'Unknown album': 'آلبوم ناشناس',
  'Nothing here yet': 'هنوز چیزی اینجا نیست',
  'Save songs with the heart to find them here.':
      'روی قلب بزنید تا آهنگ اینجا ذخیره شود.',
  'Your listening history will appear here as you play music.':
      'با پخش موسیقی، سابقهٔ شنیدن شما اینجا نمایش داده می‌شود.',
  'Album artist tags are not stored by this library.':
      'برچسب هنرمند آلبوم در این کتابخانه ذخیره نمی‌شود.',
  'Genre tags are not stored by this library.':
      'برچسب سبک در این کتابخانه ذخیره نمی‌شود.',
  'Sort songs': 'مرتب‌سازی آهنگ‌ها',
  'File not on this device': 'این فایل روی این دستگاه نیست',
  'Backup & restore': 'پشتیبان‌گیری و بازیابی',
  'Playlists, favorites, play counts and lyrics':
      'فهرست‌ها، علاقه‌مندی‌ها، آمار پخش و متن آهنگ‌ها',
  'Online and synced LRC lyrics': 'متن آهنگ آنلاین و همگام با LRC',
  'Start playback to find or edit lyrics.':
      'برای پیدا کردن یا ویرایش متن، ابتدا آهنگی پخش کنید.',
  'Lyrics': 'متن آهنگ',
  'Edit lyrics': 'ویرایش متن آهنگ',
  'Import LRC file': 'وارد کردن فایل LRC',
  'Add at least one valid LRC timestamp.':
      'دست‌کم یک زمان معتبر LRC وارد کنید.',
  'Choose a UTF-8 LRC file under 512 KB.':
      'یک فایل LRC با رمزگذاری UTF-8 و حجم کمتر از ۵۱۲ کیلوبایت انتخاب کنید.',
  'Lyrics could not be saved.': 'ذخیرهٔ متن آهنگ انجام نشد.',
  'Follow playback': 'دنبال کردن پخش',
  'Replace saved lyrics?': 'متن ذخیره‌شده جایگزین شود؟',
  'The online result will replace your saved lyrics for this track.':
      'نتیجهٔ آنلاین جایگزین متن ذخیره‌شدهٔ این آهنگ می‌شود.',
  'Replace': 'جایگزینی',
  'Plain lyrics': 'متن ساده',
  'Paste or write the lyrics here': 'متن آهنگ را اینجا وارد کنید',
  'Synced LRC': 'متن همگام LRC',
  'Find lyrics online': 'پیداکردن متن آهنگ در اینترنت',
  'Lyrics from LRCLIB': 'متن آهنگ از LRCLIB',
  'Saved on this device': 'ذخیره‌شده روی این دستگاه',
  'No lyrics found online yet': 'هنوز متنی در اینترنت پیدا نشد',
  'Lyrics are looked up by song title and artist':
      'جست‌وجو با نام آهنگ و هنرمند انجام می‌شود',
  'Lyrics not found': 'متنی برای این آهنگ پیدا نشد',
  'Lyrics could not be loaded. Check your connection.':
      'بارگیری متن آهنگ ممکن نشد؛ اتصال اینترنت را بررسی کنید.',
  'Add lyrics yourself, or search again when you are online.':
      'متن را دستی اضافه کنید یا هنگام اتصال دوباره جست‌وجو کنید.',
  'Add lyrics': 'افزودن متن آهنگ',
  'Open lyrics': 'بازکردن متن آهنگ',
  'Export library backup': 'خروجی پشتیبان کتابخانه',
  'Backup exported': 'پشتیبان ذخیره شد',
  'Backup could not be exported': 'ذخیرهٔ پشتیبان انجام نشد',
  'Restore this backup?': 'این پشتیبان بازیابی شود؟',
  'Restored playlists replace playlists with the same ID. Music files are not copied; missing songs will reconnect when they are found in your library.': 'فهرست‌هایی با شناسهٔ یکسان جایگزین می‌شوند. فایل‌های موسیقی کپی نمی‌شوند؛ آهنگ‌های پیدا نشده پس از یافتن در کتابخانه پیوند می‌خورند.',
  'Choose an Auralis backup': 'انتخاب پشتیبان آرالیس',
  'Backup restored': 'پشتیبان بازیابی شد',
  'Backup could not be restored': 'بازیابی پشتیبان انجام نشد',
  'The backup file is too large.': 'حجم فایل پشتیبان بیش از حد مجاز است.',
  'This file is not a valid Auralis backup.':
      'این فایل پشتیبان معتبر آرالیس نیست.',
  'Take your library with you': 'کتابخانه‌ات را همراه داشته باش',
  'Backups include playlists, favorites, listening counts and saved lyrics. Your audio files stay on the device.': 'پشتیبان شامل فهرست‌ها، علاقه‌مندی‌ها، آمار شنیدن و متن آهنگ‌هاست. فایل‌های صوتی روی دستگاه می‌مانند.',
  'Export backup': 'گرفتن پشتیبان',
  'Save a portable Auralis JSON file': 'ذخیرهٔ فایل پشتیبان قابل‌انتقال آرالیس',
  'Restore backup': 'بازیابی پشتیبان',
  'Import an Auralis backup file': 'واردکردن فایل پشتیبان آرالیس',
  'Press back again to exit': 'برای بستن برنامه، دوباره بازگشت را بزنید',
  'Title': 'نام آهنگ',
  'Artist': 'هنرمند',
  'Album': 'آلبوم',
  'Duration': 'مدت',
  'Play all': 'پخش همه',
  'Play': 'پخش',
  'Pause': 'مکث',
  'Replay': 'پخش دوباره',
  'Next': 'بعدی',
  'Previous': 'قبلی',
  'Shuffle': 'پخش تصادفی',
  'Shuffle on': 'پخش تصادفی روشن است',
  'Repeat off': 'تکرار خاموش است',
  'Repeat all': 'تکرار همه',
  'Repeat one': 'تکرار یک آهنگ',
  'Search your music': 'جست‌وجو در موسیقی شما',
  'Find something to play': 'آهنگی برای پخش پیدا کنید',
  'Search by song, artist, album, playlist, or file name.':
      'با نام آهنگ، هنرمند، آلبوم، فهرست یا فایل جست‌وجو کنید.',
  'No results': 'نتیجه‌ای پیدا نشد',
  'Try a different spelling or search for another title.':
      'املای دیگری را امتحان کنید یا عنوان دیگری را جست‌وجو کنید.',
  'Clear search': 'پاک‌کردن جست‌وجو',
  'Now playing': 'در حال پخش',
  'Open player': 'باز کردن پخش‌کننده',
  'Local library': 'کتابخانهٔ محلی',
  'Collapse player': 'بستن نمای پخش',
  'More options': 'گزینه‌های بیشتر',
  'Nothing playing': 'آهنگی در حال پخش نیست',
  'Pick a song from your library to start listening.':
      'برای شروع، آهنگی از کتابخانه انتخاب کنید.',
  'Playback progress': 'موقعیت پخش',
  'Playback speed': 'سرعت پخش',
  'Tap to see the lyrics': 'برای دیدن متن آهنگ بزنید',
  'Swipe up or tap to see the lyrics': 'برای دیدن متن آهنگ، به بالا بکشید یا لمس کنید.',
  'Track options': 'گزینه‌های آهنگ',
  'Track details': 'جزئیات آهنگ',
  'Set as': 'تنظیم به‌عنوان',
  'Ringtone': 'آهنگ زنگ',
  'Notification': 'اعلان',
  'Share': 'اشتراک‌گذاری',
  'Delete this track?': 'این آهنگ حذف شود؟',
  'The audio file will be permanently deleted from this device and removed from your Auralis library and playlists.':
      'فایل صوتی برای همیشه از دستگاه حذف و از کتابخانه و فهرست‌های آرالیس پاک می‌شود.',
  'Track deleted': 'آهنگ حذف شد',
  'File name': 'نام فایل',
  'Availability': 'وضعیت دسترسی',
  'Available': 'در دسترس',
  'File unavailable': 'فایل در دسترس نیست',
  'Ringtone updated': 'آهنگ زنگ به‌روزرسانی شد',
  'Notification sound updated': 'صدای اعلان به‌روزرسانی شد',
  'The action could not be completed.': 'انجام این عملیات ممکن نشد.',
  'This action is not available on this device.':
      'این عملیات در این دستگاه در دسترس نیست.',
  'The track could not be deleted.': 'حذف آهنگ ممکن نشد.',
  'Unable to play this track. Check that the audio file is still accessible.':
      'پخش ممکن نیست. بررسی کنید فایل صوتی همچنان در دسترس باشد.',
  'Add to favorites': 'افزودن به علاقه‌مندی‌ها',
  'Remove favorite': 'حذف از علاقه‌مندی‌ها',
  'Queue': 'صف پخش',
  'Up next': 'در ادامه',
  'Previously played': 'آهنگ‌های قبلی',
  'Queue is empty': 'صف پخش خالی است',
  'Use a song’s menu to add it to the queue.':
      'از منوی آهنگ آن را به صف اضافه کنید.',
  'Queue is shown in source order while shuffle is on.':
      'در حالت تصادفی، صف به ترتیب اصلی نمایش داده می‌شود.',
  'Clear queue': 'پاک‌کردن صف',
  'Clear the queue?': 'صف پخش پاک شود؟',
  'Playback will stop and all tracks will be removed from the queue.':
      'پخش متوقف می‌شود و همهٔ آهنگ‌ها از صف حذف می‌شوند.',
  'Remove from queue': 'حذف از صف',
  'Reorder': 'تغییر ترتیب',
  'Play next': 'پخش در نوبت بعدی',
  'Add to queue': 'افزودن به صف',
  'Added to queue': 'به صف اضافه شد',
  'Queued to play next': 'به نوبت پخش بعدی اضافه شد',
  'Turn off shuffle to place a track directly after this one.':
      'برای قرار دادن آهنگ در نوبت بعدی، پخش تصادفی را خاموش کنید.',
  'New playlist': 'فهرست جدید',
  'No playlists yet': 'هنوز فهرستی ندارید',
  'Save a set for a mood, a moment, or a long drive.': 'برای حال‌وهوایی خاص، لحظه‌ای به‌یادماندنی یا یک سفر طولانی فهرستی بسازید.',
  'Playlist name': 'نام فهرست',
  'Rename playlist': 'تغییر نام فهرست',
  'Delete playlist?': 'فهرست حذف شود؟',
  'Your music files will stay on this device.':
      'فایل‌های موسیقی روی دستگاه باقی می‌مانند.',
  'Select all': 'انتخاب همه',
  'Deselect all': 'لغو انتخاب همه',
  'selected': 'انتخاب‌شده',
  'Play selected': 'پخش موارد انتخاب‌شده',
  'Add selected tracks to queue': 'افزودن آهنگ‌های انتخاب‌شده به صف',
  'Add selected tracks to playlist': 'افزودن آهنگ‌های انتخاب‌شده به فهرست',
  'Add selected tracks to favorites': 'افزودن آهنگ‌های انتخاب‌شده به علاقه‌مندی‌ها',
  'Remove selected tracks from favorites': 'حذف آهنگ‌های انتخاب‌شده از علاقه‌مندی‌ها',
  'App background': 'پس‌زمینهٔ برنامه',
  'Set a photo for the app background': 'برای پس‌زمینهٔ برنامه یک عکس انتخاب کنید',
  'Custom image active': 'تصویر پس‌زمینهٔ سفارشی فعال است',
  'Could not set the background image.': 'تنظیم تصویر پس‌زمینه ممکن نشد.',
  'Choose background image': 'انتخاب تصویر پس‌زمینه',
  'Change background image': 'تغییر تصویر پس‌زمینه',
  'Remove background image': 'حذف تصویر پس‌زمینه',
  'The selected image could not be opened.': 'تصویر انتخاب‌شده باز نشد.',
  'Play statistics': 'آمار پخش آهنگ‌ها',
  'Total plays': 'مجموع دفعات پخش',
  'No plays yet': 'هنوز آهنگی پخش نشده است',
  'Share selected tracks': 'اشتراک‌گذاری آهنگ‌های انتخاب‌شده',
  'Delete selected tracks?': 'آهنگ‌های انتخاب‌شده حذف شوند؟',
  'The selected audio files will be permanently deleted from this device and removed from your Auralis library and playlists.': 'فایل‌های صوتی انتخاب‌شده برای همیشه از دستگاه حذف و از کتابخانه و فهرست‌های آرالیس پاک می‌شوند.',
  'Tracks deleted': 'آهنگ‌ها حذف شدند',
  'Could not share the selected tracks.': 'اشتراک‌گذاری آهنگ‌های انتخاب‌شده ممکن نشد.',
  'Add to playlist': 'افزودن به فهرست',
  'Added to playlist': 'به فهرست اضافه شد',
  'Add tracks': 'افزودن آهنگ‌ها',
  'This playlist is empty': 'این فهرست خالی است',
  'Add songs from your library to make it yours.':
      'آهنگ‌هایی از کتابخانه به این فهرست اضافه کنید.',
  'All library tracks are already in this playlist.':
      'همهٔ آهنگ‌های کتابخانه در این فهرست هستند.',
  'Remove from playlist': 'حذف از فهرست',
  'Create': 'ایجاد',
  'Save': 'ذخیره',
  'Delete': 'حذف',
  'Cancel': 'لغو',
  'Done': 'انجام شد',
  'Clear': 'پاک‌کردن',
  'Back': 'بازگشت',
  'Retry': 'تلاش دوباره',
  'Import music': 'وارد کردن موسیقی',
  'Add your own music. Auralis reads supported audio files available on this device.': 'موسیقی خودتان را اضافه کنید. آرالیس فایل‌های صوتی پشتیبانی‌شده روی دستگاه را می‌خواند.',
  'Choose files': 'انتخاب فایل‌ها',
  'Choose one or more audio files.': 'یک یا چند فایل صوتی انتخاب کنید.',
  'Choose a folder': 'انتخاب پوشه',
  'Include audio files in its subfolders.':
      'فایل‌های صوتی زیرپوشه‌ها هم بررسی می‌شوند.',
  'Importing music…': 'در حال وارد کردن موسیقی…',
  'Import complete': 'وارد کردن تکمیل شد',
  'No new tracks were added. Files may already be in your library or may be unsupported.': 'آهنگ تازه‌ای اضافه نشد. ممکن است فایل‌ها قبلاً وارد شده یا پشتیبانی نشوند.',
  'Music could not be imported. Check file or folder access and try again.': 'وارد کردن موسیقی ممکن نبود. دسترسی به فایل یا پوشه را بررسی کنید و دوباره تلاش کنید.',
  'Something went wrong. Please try again.':
      'خطایی رخ داد. لطفاً دوباره تلاش کنید.',
  'Opening your library…': 'در حال باز کردن کتابخانه…',
  'Could not open your library': 'کتابخانه باز نشد',
  'Restart Auralis and check that device storage is available.':
      'آرالیس را دوباره باز کنید و از در دسترس بودن حافظهٔ دستگاه مطمئن شوید.',
  'Appearance': 'ظاهر',
  'Theme': 'پوسته',
  'Make it yours': 'به سلیقهٔ شما',
  'Choose a color world for your music.':
      'رنگ‌وهوای موسیقی خود را انتخاب کنید.',
  'Obsidian': 'ابسیدین',
  'Midnight charcoal with an electric cyan accent.':
      'زغالیِ نیمه‌شب با آبی فیروزه‌ای روشن.',
  'Amethyst': 'آمتیست',
  'Deep plum with soft lavender highlights.':
      'بنفش آلویی با درخشش ملایم اسطوخودوسی.',
  'Porcelain': 'چینی',
  'Warm ivory and muted teal.': 'عاجی گرم و سبزآبی ملایم.',
  'Sunset': 'غروب',
  'Warm aubergine with coral and amber.': 'بادمجانی گرم با مرجانی و کهربایی.',
  'Spotify': 'اسپاتیفای',
  'Deep black surfaces with fresh Spotify-inspired green.':
      'سطوح مشکی عمیق با سبز درخشان الهام‌گرفته از اسپاتیفای.',
  'SoundCloud': 'ساوندکلاود',
  'Dark charcoal with vivid SoundCloud-inspired orange.':
      'زغالی تیره با نارنجی زنده و الهام‌گرفته از ساوندکلاود.',
  'Aurora': 'شفق قطبی',
  'Midnight blue with glowing teal and periwinkle.':
      'آبی نیمه‌شب با سبزآبی درخشان و آبی پری‌وینکل.',
  'Forest': 'جنگل',
  'Quiet evergreen tones with soft moss highlights.':
      'رنگ‌های سبز همیشه‌سبز با درخشش ملایم خزه‌ای.',
  'Rose Quartz': 'رز کوارتز',
  'Deep rose with blush pink and lavender accents.':
      'رز تیره با صورتی ملایم و تأکیدهای اسطوخودوسی.',
  'Language': 'زبان',
  'Device language': 'زبان دستگاه',
  'English': 'انگلیسی',
  'Persian': 'فارسی',
  'Playback': 'پخش',
  'Audio': 'صدا',
  'Audio effects': 'جلوه‌های صوتی',
  'Android equalizer and sound presets': 'اکولایزر اندروید و حالت‌های صدا',
  'Equalizer': 'اکولایزر',
  'Customize the sound of every track in Auralis.':
      'صدای همهٔ آهنگ‌های آرالیس را تنظیم کنید.',
  'Your sound profile is saved for all tracks and applies automatically when the equalizer is enabled.':
      'پروفایل صدا برای همهٔ آهنگ‌ها ذخیره می‌شود و هر زمان اکولایزر روشن باشد به‌طور خودکار اعمال خواهد شد.',
  'The device equalizer could not be queried. Your profile stays saved and applies when equalizer support is available and enabled.':
      'اطلاعات اکولایزر دستگاه دریافت نشد؛ پروفایل ذخیره می‌ماند و هر زمان پشتیبانی اکولایزر در دسترس و روشن باشد اعمال خواهد شد.',
  'Changes affect every track played in Auralis.':
      'تغییرها برای تمام آهنگ‌هایی که در آرالیس پخش می‌شوند اعمال می‌شوند.',
  'You can adjust your sound profile even while the equalizer is off.':
      'حتی زمانی که اکولایزر خاموش است می‌توانید پروفایل صدا را تنظیم کنید.',
  'Presets': 'حالت‌های آماده',
  'Flat': 'متعادل',
  'Bass': 'باس',
  'Vocals': 'صدای خواننده',
  'Treble': 'زیر',
  'Equalizer bands': 'باندهای اکولایزر',
  'Changes affect real Android playback and stay saved.':
      'تغییرها روی پخش واقعی اندروید اعمال و ذخیره می‌شوند.',
  'Play a track to open the equalizer.':
      'برای بازکردن اکولایزر ابتدا آهنگی پخش کنید.',
  'Audio effects run on the Android player and your settings are saved on this device.': 'جلوه‌های صدا روی پخش‌کنندهٔ اندروید اجرا می‌شوند و تنظیم‌ها روی همین دستگاه می‌مانند.',
  'Equalizer could not be opened.': 'اکولایزر باز نشد.',
  'Try again while a track is loaded.':
      'پس از بارگذاری یک آهنگ دوباره تلاش کنید.',
  'Audio effect could not be applied.': 'اعمال جلوهٔ صوتی ممکن نشد.',
  'About Auralis': 'دربارهٔ آرالیس',
  'Developer': 'توسعه‌دهنده',
  'Explore more projects and updates from the developer.':
      'پروژه‌ها و تازه‌های بیشتر توسعه‌دهنده را ببینید.',
  'Could not open the GitHub profile.': 'باز کردن صفحهٔ گیت‌هاب ممکن نشد.',
  'An offline player for your local music collection.':
      'پخش‌کنندهٔ آفلاین برای مجموعهٔ موسیقی شما.',
  'Edit metadata': 'ویرایش اطلاعات آهنگ',
  'Track title': 'عنوان آهنگ',
  'Album artist': 'هنرمند آلبوم',
  'Genre': 'سبک موسیقی',
  'Track number': 'شماره آهنگ',
  'Album artwork': 'تصویر آلبوم',
  'Choose a new cover image for this track.': 'یک تصویر جدید برای کاور این آهنگ انتخاب کنید.',
  'Change artwork': 'تغییر تصویر کاور',
  'Choose a JPG, PNG, or WebP image.': 'یک تصویر با فرمت JPG، PNG یا WebP انتخاب کنید.',
  'Artwork must be smaller than 12 MB.': 'حجم تصویر کاور باید کمتر از ۱۲ مگابایت باشد.',
  'The selected image could not be read.': 'خواندن تصویر انتخاب‌شده ممکن نشد.',
  'A title is required.': 'وارد کردن عنوان آهنگ الزامی است.',
  'Enter a valid track number.': 'یک شماره آهنگ معتبر وارد کنید.',
  'Track metadata updated.': 'اطلاعات آهنگ به‌روزرسانی شد.',
  'Track metadata could not be saved.': 'ذخیره اطلاعات آهنگ انجام نشد.',
  'Save changes': 'ذخیره تغییرات',
  'Close': 'بستن',
  'Open-source licenses': 'مجوزهای متن‌باز',
  'Create custom theme': 'ساخت تم سفارشی',
  'Choose a built-in palette or create your own colors.': 'یک پالت آماده انتخاب کنید یا رنگ‌های دلخواه خود را بسازید.',
  'Built-in themes': 'تم‌های پیش‌فرض',
  'Your presets': 'پیش‌تنظیم‌های شما',
  'No custom themes yet': 'هنوز تم سفارشی ندارید',
  'Create a palette, choose every color, and save it here for later.': 'یک پالت بسازید، رنگ‌های آن را انتخاب کنید و برای استفادهٔ بعدی ذخیره کنید.',
  'Delete this theme?': 'این تم حذف شود؟',
  'This preset will be removed from this device.': 'این پیش‌تنظیم از این دستگاه حذف خواهد شد.',
  'Theme actions': 'عملیات تم',
  'Edit': 'ویرایش',
  'Customize theme': 'شخصی‌سازی تم',
  'Preset name': 'نام پیش‌تنظیم',
  'Give your palette a name': 'برای پالت خود نامی انتخاب کنید',
  'Choose every color': 'انتخاب تمام رنگ‌ها',
  'Each color is independent. Changes are previewed here and applied to the app when you save.': 'هر رنگ مستقل است. تغییرات در همین صفحه پیش‌نمایش می‌شوند و پس از ذخیره روی برنامه اعمال خواهند شد.',
  'Background': 'پس‌زمینه',
  'Main app background': 'پس‌زمینهٔ اصلی برنامه',
  'Surface': 'سطح',
  'Cards, sheets and panels': 'کارت‌ها، پنل‌ها و برگه‌ها',
  'Raised surface': 'سطح برجسته',
  'Elevated cards and controls': 'کارت‌ها و کنترل‌های برجسته',
  'Primary accent': 'رنگ تأکیدی اصلی',
  'Main actions, selection and progress': 'عملیات اصلی، انتخاب و نوار پیشرفت',
  'Secondary accent': 'رنگ تأکیدی ثانویه',
  'Secondary actions and ambient highlights': 'عملیات ثانویه و بازتاب‌های محیطی',
  'Main text': 'متن اصلی',
  'Titles and primary content': 'عنوان‌ها و محتوای اصلی',
  'Muted text': 'متن کم‌رنگ',
  'Descriptions, hints and inactive labels': 'توضیحات، راهنماها و برچسب‌های غیرفعال',
  'Text contrast': 'کنتراست متن',
  'Low contrast may make text difficult to read.': 'کنتراست پایین ممکن است خواندن متن را دشوار کند.',
  'Save preset': 'ذخیرهٔ پیش‌تنظیم',
  'Use this color': 'استفاده از این رنگ',
  'Hue': 'فام رنگ',
  'Saturation': 'اشباع',
  'Brightness': 'روشنایی',
  'HEX color': 'رنگ HEX',
  'Enter a name for this theme.': 'برای این تم یک نام وارد کنید.',
  'Theme names can contain up to 32 characters.': 'نام تم حداکثر می‌تواند ۳۲ نویسه داشته باشد.',
  'Theme could not be saved.': 'ذخیرهٔ تم انجام نشد.',
  'Custom palette preview': 'پیش‌نمایش پالت سفارشی',
  'Light': 'روشن',
  'Dark': 'تیره',

};
