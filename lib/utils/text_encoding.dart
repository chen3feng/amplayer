import 'dart:convert';
import 'dart:typed_data';

import 'package:chinese_codec/chinese_codec.dart';

/// Decoding helpers for legacy Chinese text found in audio tags, file names
/// and playlist files.
///
/// Older MP3s commonly store GBK (Simplified Chinese) or Big5 (Traditional
/// Chinese) bytes in ID3v1 tags or in ID3v2 frames marked as ISO-8859-1.
/// Decoding those bytes as Latin-1 produces mojibake such as `ÄþÏÄ`. The
/// helpers below detect the real encoding and recover the original text.

/// Frequent Chinese characters (Simplified and Traditional) used to score
/// decoding candidates. Correctly decoded text is mostly made of these;
/// wrong-encoding garbage tends to produce rare ideographs.
const String _commonHanzi = '''
的一是不了在人有我他这个们中来上大为和国地到以说时要就出会可也你对生能而子那得于着下自之年过发后作里用道行所然家种事成方多经么去法学如都同现当没动面起看定天分还进好小部其些主样理心她本前开但因只从想实日军者意无力它与长把机十民第公此已工使情明性知全三又关点正业外将两高间由问很最重并物手应战向头文体政美相见被利什二等产或新己制身果加西斯月话合回特代内信表化老给世位次度门任常先海通教儿原东声提立及比员解水名真论处走义各入几口认条平系气题活尔更别打女变四神总何电数安少报才结反受目太量再感建务做接必场件计管期市直德资命山金指克许统区保至队形社便空决治展马科司五基眼书非则听白却界达光放强即像难且权思王象完设式色路记南品住告类求据程北边死张该交规万取拉格望觉术领共确传师观清今切院让识候带导争运笑飞风步改收根干造言联持组每济车亲极林服快办议往元英士证近失转夫令准布始怎呢存未远叫台单影具罗字爱击流备兵连调深商算质团集百需价花党华城石级整府离况亚请技际约示复病息究线似官火断精满支视消越器容照须九增研写称企八功吗包片史委乎查轻易早曾除农找装广显吧阿李标谈吃图念六引历首医局突专费号尽另周较注语仅考落青随选列武红响虽推势参希古众构房半节土投某案黑维革划敌致陈律足态护七兴派孩验责营星够章音跟志底站严巴例防族供效续施留讲型料终答紧黄绝奇察母京段依批群项故按河米围江织害斗双境客纪采举杀攻父苏密低朝友诉止细愿千值仍男钱破网热助倒育属坐帝限船脸职速刻乐否刚威毛状率甚独球般普怕弹校苦创假久错承印晚兰试股拿脑预谁益阳若哪微尼继送急血惊伤素药适波夜省初喜卫源食险待述陆习置居劳财环排福纳欢雷警获模充负云停木游龙树疑层冷洲冲射略范竟句室异激汉村哈策演简卡罪判担州静退既衣您宗积余痛检差富灵协角占配征修皮挥胜降阶审沉坚善妈刘读啊超免压银买皇养伊怀执副乱抗犯追帮宣佛岁航优怪香著田铁控税左右份穿艺背阵草脚概恶块顿敢守酒岛托央户烈洋哥索胡款靠评版宝座释景顾弟登货互付伯慢欧换闻危忙核暗姐介坏讨丽良序升监临亮露永呼味野架域沙掉括舰鱼杂误湾吉减编楚肯测败屋跑梦散温困剑渐封救贵枪缺楼县尚毫移娘朋画班智亦耳恩短掌恐遗固席松秘谢鲁遇康虑幸均销钟诗藏赶剧票损忽巨炮旧端探湖录叶春乡附吸予礼港雨呀板庭妇归睛饭额含顺输摇招婚脱补谓督毒油疗旅泽材灭逐莫笔亡鲜词圣择寻厂睡博勒烟授诺伦岸奥唐卖俄炸载洛健堂旁宫喝借君禁阴园谋避抓荣姑孙逃牙束跳顶玉镇雪午练迫爷篇肉嘴馆遍凡础洞卷坦牛宁纸诸训私庄祖丝翻暴森塔默握戏隐熟骨访弱蒙歌店鬼软典欲萨伙遭盘爸扩盖弄雄稳忘亿刺拥徒姆杨齐赛趣曲刀床迎冰虚玩析窗醒妻透购替塞努休虎扬途侵刑绿兄迅套贸毕唯谷轮库迹尤竞街促延震弃甲伟麻川申缓潜闪售灯针哲络抵朱埃抱鼓植纯夏忍页杰筑折郑贝尊吴秀混臣雅振染盛怒舞圆搞狂措姓残秋培迷诚宽宇猛摆梅毁伸摩盟末乃悲拍丁赵硬麦蒋操耶阻订彩抽赞魔纷沿喊违妹浪汇币丰蓝殊献桌啦瓦莱援译夺汽烧距裁偏符勇触课敬尾仪旅

這個們來國說時會為對過發後裡麼種現當沒動進還開實點經樣關從與長機見產權東聲車親極學語書畫愛臺灣樂聽專輯歡響間開始結束閉啟選擇播暫停止下首量隨重複單列表編輯藝術家曲目名稱檔路徑資料夾網連線設定項說明於助離開確定取消儲存載入匯入匯出刪除新增修改更新檢查尋找取代複製貼剪復原重做全選取排序篩搜尋結果顯示隱藏視窗面板等化器均衡播放媒體庫封歌詞手團年份類型風格比特率取樣聲道立體時長秒分鐘小時天星期月今昨明上午晚早中午
倫周杰五月蔡依林張學友王力宏陳奕迅鄧麗君劉德華俊告白氣球晴天稻香北萬年朋友海闊空光輝歲月真溫柔勇希望夢想永遠幸福快樂傷寂寞思念離別重逢戀親寶貝天使惡魔世界宇宙星空亮太陽彩虹海洋大地山川河流城市鄉村街站飛火汽空間生命活人青春華故事傳說神話英雄美姑娘小姐先生老師同學家父母兄弟姐妹爺奶婆爸媽哥姐弟妹兒子女孩子嬰少年男人女人情戀愛陌路過客歸故知音己紅顏藍顏夢中眼身邊遠方異涯角邊疆草原沙漠森林花園公園廣場學校醫院銀行商店餐廳咖啡酒吧電影電視電腦手機路民族文化歷史地數學科文哲宗教信仰自由平等博戰爭革命政治經濟社會法律道德倫理教育習工作事業職理想目標計畫未來過去現小說戲劇歌曲旋律節奏和聲樂器鋼琴吉他提琴鼓笛二胡古箏琵琶
風雲霧霜冰雪影色橙綠藍紫灰銀銅鐵石玉珠龜鯉鯨鯊獅象狗貓雞鴨鵝鷹蝶蜂蟬蛙蛇狐狼熊猴兔鼠豬鹿鶴鳳凰麒麟
將雙截棍剛楓擱淺龍捲呸倫杰蔡張學友王力宏陳奕迅鄧麗君劉德華俊傑告氣球稻臺萬闊輝歲溫柔希夢永遠幸福樂傷寂思離別逢戀親寶貝惡魔宇宙陽彩虹洋城鄉村飛汽間活青華故傳說神話英雄姑娘姐師同學父母兄弟爺奶婆媽哥兒女嬰男過客歸紅顏藍邊遠異疆草沙森林園廣場醫院校銀商餐廳咖啡酒電影視腦機族歷地數科哲宗信自由平等博戰爭革政經社會法律道德倫理教育習工作業職理想目標計畫未來現小說戲劇歌曲旋律節奏和聲樂器鋼琴吉他提琴鼓笛二胡古箏琵琶
楓擱淺龍捲雙截棍將剛呸倫杰蔡依林張學友王力宏陳奕迅鄧麗君劉德華林俊傑告白氣球晴天稻香臺北愛你一萬年朋友海闊天空光輝歲月真的愛你突然好想你十年月亮代表我的心吻別忘情水倒帶唯一江南千里之外青花瓷菊花台夜曲七里香東風破髮如雪安靜龍捲風星晴簡單愛開不了口上海一九四三爸我回來了忍者雙截棍最後的戰役以父之名將軍三年二班妳聽得到同一種調調她的睫毛愛情懸崖梯田雙刀布拉格廣場騎士精神說愛你看我七十二變馬德里不思議日不落野蠻遊戲舞孃特務大藝術家玫瑰少年怪美的演員醜八怪認真的雪你還要我怎樣剛剛好方圓幾里
''';

final Set<int> _commonHanziSet = _commonHanzi.runes.toSet();

bool _isHan(int r) =>
    (r >= 0x4E00 && r <= 0x9FFF) ||
    (r >= 0x3400 && r <= 0x4DBF) ||
    (r >= 0xF900 && r <= 0xFAFF);

bool _isHanPunct(int r) =>
    (r >= 0x3000 && r <= 0x303F) || // CJK symbols and punctuation
    (r >= 0xFF00 && r <= 0xFFEF); // fullwidth forms

bool _isAsciiLetter(int r) =>
    (r >= 0x41 && r <= 0x5A) || (r >= 0x61 && r <= 0x7A);

bool _hasControl(String s) {
  for (final r in s.runes) {
    if (r < 0x20 && r != 0x09 && r != 0x0A && r != 0x0D) return true;
    if (r >= 0x7F && r <= 0x9F) return true;
  }
  return false;
}

/// Scores a decoding candidate. Higher is more plausible Chinese text.
double _scoreCandidate(String s) {
  final runes = s.runes.toList(growable: false);
  if (runes.isEmpty) return -100;

  double score = 0;
  var han = 0;
  var common = 0;
  for (var i = 0; i < runes.length; i++) {
    final r = runes[i];
    if (_isHan(r)) {
      han++;
      if (_commonHanziSet.contains(r)) {
        common++;
        score += 2.0;
      } else {
        score -= 0.5;
      }
      // A lone ideograph wedged between Latin letters usually means the bytes
      // were not Chinese to begin with (e.g. "ztrácet" -> "ztr醕et").
      if (i > 0 &&
          i < runes.length - 1 &&
          _isAsciiLetter(runes[i - 1]) &&
          _isAsciiLetter(runes[i + 1])) {
        score -= 4.0;
      }
    } else if (_isHanPunct(r)) {
      score += 1.0;
    } else if (r < 0x80) {
      if (r == 0x09 || r == 0x0A || r == 0x0D) continue;
      if (r >= 0x20 && r != 0x7F) {
        score += 0.05;
      } else {
        score -= 5.0;
      }
    } else if (r <= 0x9F) {
      score -= 5.0;
    } else if (r == 0xFFFD) {
      score -= 10.0;
    } else {
      // Latin extended, Cyrillic, etc.: unexpected in a GBK/Big5 result.
      score -= 2.0;
    }
  }

  if (han == 0) return -100;
  if (common == 0) score -= 2.0;
  return score;
}

/// True when every byte in [bytes] is a non-ASCII byte (i.e. a byte string
/// that is nothing but high bytes, like a short GBK/Big5 word).
bool _allHighBytes(Uint8List bytes) {
  if (bytes.isEmpty) return false;
  for (final b in bytes) {
    if (b < 0x80) return false;
  }
  return true;
}

String _decodeUtf16Units(Uint8List bytes, bool littleEndian) {
  final units = <int>[];
  for (var i = 0; i + 1 < bytes.length; i += 2) {
    final u = littleEndian
        ? bytes[i] | (bytes[i + 1] << 8)
        : (bytes[i] << 8) | bytes[i + 1];
    if (u == 0) break;
    units.add(u);
  }
  return String.fromCharCodes(units);
}

bool _looksLikeUtf16(Uint8List bytes) {
  if (bytes.length < 4 || bytes.length.isOdd) return false;
  var zeroEven = 0;
  var zeroOdd = 0;
  final sample = bytes.length > 512 ? 512 : bytes.length;
  for (var i = 0; i < sample; i++) {
    if (bytes[i] == 0) {
      if (i.isEven) {
        zeroEven++;
      } else {
        zeroOdd++;
      }
    }
  }
  final half = sample ~/ 2;
  // ASCII-heavy UTF-16 text has NUL in the high byte of most code units.
  return zeroOdd > half * 0.6 || zeroEven > half * 0.6;
}

/// Decodes [input] bytes that may be UTF-8, UTF-16 (with BOM), GBK, Big5 or
/// plain Latin-1. Falls back to Latin-1 when nothing else fits.
String decodeLegacyBytes(List<int> input) {
  if (input.isEmpty) return '';
  final bytes = input is Uint8List ? input : Uint8List.fromList(input);

  // BOMs.
  if (bytes.length >= 3 &&
      bytes[0] == 0xEF &&
      bytes[1] == 0xBB &&
      bytes[2] == 0xBF) {
    return utf8.decode(bytes.sublist(3), allowMalformed: true);
  }
  if (bytes.length >= 2 && bytes[0] == 0xFF && bytes[1] == 0xFE) {
    return _decodeUtf16Units(bytes.sublist(2), true);
  }
  if (bytes.length >= 2 && bytes[0] == 0xFE && bytes[1] == 0xFF) {
    return _decodeUtf16Units(bytes.sublist(2), false);
  }
  if (_looksLikeUtf16(bytes)) {
    // NULs in the odd positions mean UTF-16LE, even positions UTF-16BE.
    var zeroEven = 0;
    var zeroOdd = 0;
    final sample = bytes.length > 512 ? 512 : bytes.length;
    for (var i = 0; i < sample; i++) {
      if (bytes[i] == 0) {
        if (i.isEven) {
          zeroEven++;
        } else {
          zeroOdd++;
        }
      }
    }
    return _decodeUtf16Units(bytes, zeroOdd >= zeroEven);
  }

  var allAscii = true;
  for (final b in bytes) {
    if (b >= 0x80) {
      allAscii = false;
      break;
    }
  }
  if (allAscii) return ascii.decode(bytes, allowInvalid: true);

  // Strict UTF-8 is a very strong signal; use it whenever it succeeds.
  String? utf8Text;
  try {
    final s = utf8.decode(bytes);
    if (!_hasControl(s)) utf8Text = s;
  } catch (_) {
    // Not UTF-8.
  }
  if (utf8Text != null) return utf8Text;

  String? gbkText;
  String? big5Text;
  try {
    final s = gbk.decode(bytes);
    if (!_hasControl(s)) gbkText = s;
  } catch (_) {
    // Invalid GBK.
  }
  try {
    final s = big5.decode(bytes);
    if (!_hasControl(s)) big5Text = s;
  } catch (_) {
    // Invalid Big5.
  }

  String? best;
  var bestScore = -1000.0;
  for (final candidate in [gbkText, big5Text]) {
    if (candidate == null) continue;
    final score = _scoreCandidate(candidate);
    if (score > bestScore) {
      best = candidate;
      bestScore = score;
    }
  }
  if (best != null && (bestScore >= 1.5 || _allHighBytes(bytes))) {
    return best;
  }

  return latin1.decode(bytes);
}

/// Repairs text that was decoded as Latin-1 from GBK, Big5 or UTF-8 bytes.
///
/// Strings that are already proper Unicode (Chinese characters, accented
/// Latin text, emoji, ...) are returned unchanged.
String repairLegacyText(String input) {
  if (input.isEmpty) return input;

  var hasHigh = false;
  for (final r in input.runes) {
    if (r > 0xFF) return input; // Real Unicode already.
    if (r >= 0x80) hasHigh = true;
  }
  if (!hasHigh) return input;

  final bytes = latin1.encode(input);
  final decoded = decodeLegacyBytes(bytes);
  return decoded;
}

/// Repairs a nullable string, keeping `null` as `null`.
String? repairLegacyTextOrNull(String? input) =>
    input == null ? null : repairLegacyText(input);
