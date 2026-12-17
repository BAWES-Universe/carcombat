// Display order follows the artwork strip. Changes here affect both the
// scene selector and the driver profiles. Stats and names follow CarRoster.
export const drivers = [
  {
    id: 'hero', number: '27', name: ['Ghalia', 'غالية'], car: 'Inferno', color: '#ff7036',
    place: ['Jahra', 'الجهراء'], role: ['Mechanic', 'ميكانيكية'],
    story: ['She built her first V8 in her father’s garage. He still keeps her first burnt piston. Now she has until sunrise to save the shop.', 'ركّبت أول محرّك V8 في كراج أبوها، وإلى اليوم محتفظ بأول مكبس احترق منها. الحين لازم تنقذ الكراج قبل الشروق.'],
    special: 'Red Tide', effect: ['Blast rivals within 16 metres.', 'تفجير الخصوم ضمن ١٦ مترًا.']
  },
  {
    id: 'police', number: '05', name: ['Bader', 'بدر'], car: 'Enforcer', color: '#6ecbff',
    place: ['Salmiya', 'السالمية'], role: ['Angler', 'حدّاق'],
    story: ['The fastest man on Gulf Road retired to fish. His old crew bet he couldn’t win again. Bader took that bet.', 'أسرع واحد على شارع الخليج تقاعد وصار يروح حداق. ربعه تحدّوه يفوز مرّة ثانية، وبدر قبل التحدّي.'],
    special: 'Whiteout', effect: ['Stun exposed rivals within 17 metres.', 'شلّ حركة الخصوم المكشوفين ضمن ١٧ مترًا.']
  },
  {
    id: 'desert', number: '81', name: ['Hessa', 'حصّة'], car: 'Sandstorm', color: '#ffc755',
    place: ['Mutla', 'المطلاع'], role: ['Pathfinder', 'دليلة البر'],
    story: ['When a sandstorm trapped her family in Mutla, Hessa led them out by touch. She was twelve. Now other drivers follow her tracks.', 'لما حاصر الغبار أهلها في المطلاع، طلّعتهم من العاصفة وهي تتحسّس الطريق. عمرها كان ١٢ سنة. الحين السائقين يتبعون أثرها.'],
    special: 'Sirocco', effect: ['Hurl rivals away in a 20-metre gust.', 'إبعاد الخصوم بهبّة ريح مداها ٢٠ مترًا.']
  },
  {
    id: 'raider', number: '13', name: ['Mishal', 'مشعل'], car: 'Raider', color: '#ff78bb',
    place: ['Qurain', 'القرين'], role: ['Night courier', 'مندوب ليلي'],
    story: ['A night courier with a perfect record. Even at rush hour, the karak arrives hot. Good luck catching him on an empty road.', 'مندوب توصيل بالليل، ولا مرّة تأخّر. حتى بعزّ الزحمة يوصل الكرك حار. تخيّل تلحقه والشارع فاضي.'],
    special: 'Ghost Run', effect: ['Refill Heat and gain a two-second shield.', 'تعبئة الحرارة مع درع لثانيتين.']
  },
  {
    id: 'toxic', number: '39', name: ['Noor', 'نور'], car: 'Sludge', color: '#b2f45c',
    place: ['Ahmadi', 'الأحمدي'], role: ['Chemist', 'كيميائية'],
    story: ['The refinery’s top chemist drives a car built from waste. A win tonight pays for the next experiment.', 'أشطر كيميائية بالمصفاة صنعت سيارتها من المخلّفات. جائزة الليلة بتموّل تجربتها الجاية.'],
    special: 'Black Rain', effect: ['Drain armour from rivals within 18 metres.', 'استنزاف دروع الخصوم ضمن ١٨ مترًا.']
  },
  {
    id: 'scrap', number: '64', name: ['Rashed', 'راشد'], car: 'Scrapjaw', color: '#f1a44a',
    place: ['Shuwaikh', 'الشويخ'], role: ['Port welder', 'لحّام الميناء'],
    story: ['Rashed can weld a wreck back together before the next ship docks. Tonight his crew’s last tow truck is on the line.', 'راشد يلحم حطام سيارة ويردّها مثل أول قبل ما توصل السفينة الثانية. الليلة آخر ونش عند ربعه على المحكّ.'],
    special: 'Drydock', effect: ['Repair 30 armour with a one-second shield.', 'استعادة ٣٠ نقطة درع مع حماية لثانية.']
  }
];

export const modes = [
  { name: 'Dust Crown', shot: 'sky-array',
    copy: ['Up to 32 cars. One shrinking eye in the sandstorm. Hunt for weapons across Wafra and Jal Al-Zor, or pair up for rescues in Dust Duos.', 'لغاية ٣٢ سيارة في عين عاصفة رملية تضيق مع الوقت. ابحث عن الأسلحة في الوفرة وجال الزور، أو العب مع زميل وأنقذه في Dust Duos.'] },
  { name: 'Free for all', shot: 'red-tide',
    copy: ['Drift to build Heat. Boost past a homing missile, turn on your pursuer and unleash your driver’s signature attack.', 'اشحن البوست بالدرفت، وفلت من الصواريخ بالتوربو. استدر وواجه مَن يطاردك بضربة سائقك الخاصة.'] },
  { name: 'Heatball', shot: 'kickoff',
    copy: ['Two against two in Furnace Bay. Race for the kickoff, bank a shot off the corner and leap for the save.', 'اثنان ضد اثنين في خليج الأفران. اسبق خصمك للكرة، سدّد من الزاوية، واقفز لحماية مرماك.'] },
  { name: 'Night Shift', shot: 'market',
    copy: ['Six drivers have one night to settle their scores at home. Win a duel, earn a new finish, then take on the Final Call cup.', 'ستة سائقين وليلة واحدة لحسم المواجهات. اربح نزالًا لتحصل على طلاء جديد، ثم نافس على كأس Final Call.'] }
];

export const gallery = [
  ['sky-array','Jal Al-Zor','جال الزور'], ['red-tide','Red Tide','المدّ الأحمر'],
  ['kickoff','Heatball','هيت بول'], ['market','Souq After Dark','السوق ليلًا'],
  ['clash','Split-screen','الشاشة المقسّمة'], ['frontier','Wafra Frontier','الوفرة'],
  ['runway','Safat Airfield','مطار الصفاة'], ['ramp','Junkyard','السكراب']
];

// Each arena has a route or interaction players can try on their first visit.
export const tracks = [
  ['corniche','Corniche','الكورنيش','Bring down the Sea Tower and use it as a ramp.','أسقط برج البحر واستخدمه كمنحدر للقفز.'],
  ['wafra','Wafra Frontier','الوفرة','Raid the market. Lose your tail under the wadi bridges.','اقتحم السوق واهرب من مطارديك تحت جسور الوادي.'],
  ['jal','Jal Al-Zor','جال الزور','Climb the cliffs and hold the span above Kuwait Bay.','تسلّق المرتفعات وسيطر على الجسر فوق جون الكويت.'],
  ['souq','Souq After Dark','السوق ليلًا','Follow the carpets up to the rooftops.','اتبع السجاد للوصول إلى الأسطح.'],
  ['flare_field','Flare Field','حقل النفط','Shoot a wellhead to turn the road into a fire trap.','فجّر رأس بئر وخلّ النار تسدّ الدرب.'],
  ['shuwaikh','Shuwaikh Port','ميناء الشويخ','Leap over containers and drop the suspended bridge.','اقفز فوق الحاويات وأسقط الجسر المعلّق.'],
  ['desal','Desal Works','محطة التحلية','Trip a surge switch and race the current to the bridge.','شغّل مفتاح التدفّق واسبق التيار إلى الجسر.'],
  ['furnace','Furnace Bay','خليج الأفران','Bank shots off the corners under the refinery lights.','سدّد كرات مرتدة من الزوايا تحت أضواء المصفاة.'],
  ['safat','Safat Airfield','مطار الصفاة','Break into the baggage tunnel and flank the runway.','افتح نفق الأمتعة وفاجئ خصومك على المدرج.'],
  ['mutla','Mutla Ridge','المطلاع','Take Route 80 above the fight or dive into the tunnels.','اسلك طريق ٨٠ فوق المعركة أو اختبئ في الأنفاق.'],
  ['canyon','Rust Canyon','وادي الصدأ','Race for the missile on the exposed causeway.','تسابق نحو الصاروخ على الجسر المكشوف.'],
  ['junkyard','Junkyard','السكراب','Fight for the high ground at the centre of the scrapyard.','قاتل للسيطرة على المرتفع وسط ساحة السكراب.']
];

// The opening exchanges from scripts/game/night_shift.gd, before the duel.
// A car's feature photograph can be set elsewhere in Kuwait.
export const chapters = {
  hero: {
    scene: 'corniche', home: 'junkyard', rival: 'toxic',
    title: ['The first piston', 'أول مكبس'],
    pitch: ['Dad’s lease runs out at sunrise. Noor wants the bay for her prototype. I want one more night with the tools.', 'عقد كراج أبوي يخلص مع الشروق. نور تبي الكراج حق سيارتها التجريبية. أنا أبي ليلة زيادة مع عدّتي.'],
    quip: ['You kept that piston? I would’ve melted it.', 'للحين محتفظة بالمكبس؟ أنا جان صهرته.']
  },
  police: {
    scene: 'desal', home: 'corniche', rival: 'desert',
    title: ['One last cast', 'آخر رمية'],
    pitch: ['Hessa borrowed my favourite rod. She says I can have it back the day I beat her on Gulf Road. There goes my quiet retirement.', 'حصّة استعارت سنّارتي المفضّلة. تقول تردّها لي يوم أفوز عليها بشارع الخليج. راح التقاعد الهادي.'],
    quip: ['You still brake at the old roundabout.', 'للحين تدوس بريك عند الدوّار القديم.']
  },
  desert: {
    scene: 'jal', home: 'mutla', rival: 'raider',
    title: ['Follow the lights', 'اتبع اللمبات'],
    pitch: ['My brother keeps missing the turn to camp in a shamal. Mishal says his map can find it. I say follow my lights.', 'كل ما هبّ الشمال، أخوي يضيّع لفّة المخيّم. مشعل يقول خريطته تدلّيه. أنا أقول اتبع لمباتي.'],
    quip: ['No signal up here. Just your tail lights.', 'ماكو إرسال هني فوق. بس أشوف ليتاتج.']
  },
  raider: {
    scene: 'souq', home: 'souq', rival: 'police',
    title: ['Two with cardamom', 'استكانتين بالهيل'],
    pitch: ['Bader says I only know the back streets. Fine. Two teas from the souq to Qurain. Loser pays for both.', 'بدر يقول ما أعرف إلّا السكيك. زين، استكانتين شاي من السوق للقرين. اللي يخسر يحاسب عالاثنين.'],
    quip: ['Two sugars, Mishal. Don’t take the tunnel.', 'قفشتين سكّر يا مشعل. لا تاخذ النفق.']
  },
  toxic: {
    scene: 'flare_field', home: 'flare_field', rival: 'scrap',
    title: ['Second life', 'حياة ثانية'],
    pitch: ['Rashed thinks my test car belongs in his crusher. If I wreck his tow truck twice, I get his whole bin of dead motors.', 'راشد يقول سيارتي مكانها بالكبّاسة. إذا دمّرت سطحته مرّتين، آخذ كل مكاينه الخربانة.'],
    quip: ['I left a space for you in the scrap pile.', 'خلّيت لج مكان بالسكراب.']
  },
  scrap: {
    scene: 'shuwaikh', home: 'shuwaikh', rival: 'hero',
    title: ['The last tow', 'آخر سحبة'],
    pitch: ['The yard sold our tow truck by the kilo. Ghalia bought the hook. She’ll put it back if I can still drive the quay blind.', 'باعوا سطحتنا بالكيلو. غالية اشترت الخطّاف. تردّه إذا قدرت أسوق عالمينا وعيوني مغمّضة.'],
    quip: ['You welded that bumper on backwards.', 'لحمت الدعامي بالمقلوب.']
  }
};
