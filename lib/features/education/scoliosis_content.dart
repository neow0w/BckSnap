import 'package:flutter/material.dart';

/// One expandable topic in the "Learn about scoliosis" guide.
class EduSection {
  final String title;
  final IconData icon;
  final String summary;
  final List<String> points;
  final String? note;

  const EduSection({
    required this.title,
    required this.icon,
    required this.summary,
    required this.points,
    this.note,
  });
}

class EduSource {
  final String name;
  final String url;
  const EduSource(this.name, this.url);
}

/// The text of the scoliosis education module.
class ScoliosisContent {
  static const String disclaimer =
      'This guide is general education, not medical advice or a diagnosis. '
      'BckSnap is a screening aid. Only a doctor can confirm scoliosis.';

  static const List<String> quickFacts = [
    'Scoliosis is a sideways curve of the spine, often with a slight twist.',
    'It is most often found around age 10 or in the early teens, and most '
        'curves are mild.',
    'Mild curves usually do not hurt, so uneven shoulders or hips may be '
        'noticed by other people first.',
    'Finding a curve early makes it easier to stop it from getting worse.',
  ];

  static const List<EduSection> sections = [
    EduSection(
      title: 'What is scoliosis?',
      icon: Icons.accessibility_new_outlined,
      summary: 'A sideways curve of the spine.',
      points: [
        'Seen from behind, a healthy spine runs fairly straight. With '
            'scoliosis it bends to the side, often in a C or S shape, and '
            'the bones may also twist.',
        'It is usually picked up in late childhood or the early teen '
            'years, although it can show up at any age.',
        'Most cases are mild. Many people only need regular check-ups to '
            'make sure the curve is not growing.',
        'Some curves do get larger over time, which is why early '
            'detection matters.',
      ],
    ),
    EduSection(
      title: 'Signs to look for',
      icon: Icons.visibility_outlined,
      summary: 'Changes you can see in the mirror.',
      points: [
        'One shoulder sits higher, or one shoulder blade sticks out more '
            'than the other.',
        'The head is not centred over the body.',
        'One hip looks higher, the waist looks uneven, or there is a '
            'larger gap between the arm and the body on one side.',
        'When bending forward, one side of the ribs or back looks higher '
            'or more rounded than the other.',
        'Clothes may hang unevenly.',
      ],
      note:
          'Mild curves often cause no pain. That is why a screening, or '
          'someone else noticing your posture, is often how it is first '
          'found.',
    ),
    EduSection(
      title: 'Causes and risk factors',
      icon: Icons.help_outline,
      summary: 'Most of the time, the cause is not known.',
      points: [
        'The most common type has no known cause. It can run in families.',
        'Some people are born with it, because of how the spine bones '
            'formed before birth.',
        'Others are linked to conditions that affect nerves and muscles '
            '(such as cerebral palsy or muscular dystrophy), or to earlier '
            'spine or chest surgery.',
        'Heavy school bags, poor posture and soft mattresses do not cause '
            'scoliosis.',
        'You are more likely to be affected if you are 10 or older or have '
            'a family member with it. Boys and girls get mild curves about '
            'equally, but girls are more likely to have curves that get '
            'worse and need treatment.',
      ],
    ),
    EduSection(
      title: 'Back pain and scoliosis',
      icon: Icons.healing_outlined,
      summary: 'Why it can hurt, and what may help.',
      points: [
        'Pain is more common in adults with scoliosis than in children.',
        'The curve can strain back muscles, press on the discs and joints '
            'of the spine, and irritate nearby nerves.',
        'Typical complaints are low back pain, stiffness and tiredness. '
            'In mild cases it is easy to mistake for ordinary back pain.',
        'Things that may ease it: strengthening your core and back '
            'muscles, gentle stretching, swimming, yoga or Pilates, '
            'massage or warm-water therapy, and over-the-counter pain '
            'relievers used as directed.',
        'Chiropractic care should only be done with a scoliosis '
            'specialist, and it will not cure the curve.',
      ],
      note: 'Ask your doctor before starting a new exercise or medicine.',
    ),
    EduSection(
      title: 'How it is checked',
      icon: Icons.fact_check_outlined,
      summary: 'What a doctor looks at.',
      points: [
        'A doctor examines your spine, ribs, hips and shoulders, often '
            'while you bend forward.',
        'If needed, an X-ray, CT scan or MRI shows the size of the curve '
            'and what may be behind it.',
        'You may be referred to an orthopaedic (bone and joint) '
            'specialist.',
        'The size of the curve helps decide what to do next.',
      ],
    ),
    EduSection(
      title: 'Treatment options',
      icon: Icons.medical_services_outlined,
      summary: 'From watching to surgery, depending on the curve.',
      points: [
        'Observation: regular check-ups to see if the curve changes. This '
            'is common for mild curves.',
        'Bracing: a removable brace worn for much of the day, mainly for '
            'children, to stop the curve from getting worse.',
        'Casting: a cast that stays on, used in babies and young children '
            'to guide the spine as they grow.',
        'Surgery: for large or fast-worsening curves. Growing rods may be '
            'used in young children, and spinal fusion with rods and '
            'screws in teenagers and adults.',
        'Exercise and physiotherapy can help with muscle pain.',
      ],
      note:
          'The right choice depends mostly on the size of the curve and '
          'your age.',
    ),
    EduSection(
      title: 'Scoliosis in adults',
      icon: Icons.elderly_outlined,
      summary: 'A childhood curve, or one that develops with age.',
      points: [
        'It may be a curve from youth that kept progressing, or a new '
            '"degenerative" curve caused by worn discs, a narrowed spinal '
            'canal or thinning bones.',
        'Common symptoms are back pain, a visible bump on the back, leg '
            'pain or numbness from pinched nerves, tiredness and loss of '
            'height. Very large curves can cause breathlessness.',
        'Care without surgery includes pain relievers, physical therapy '
            'for core strength, posture training, keeping a healthy '
            'weight and adjusting activities. Injections can help nerve '
            'pain, and a brace may be used briefly for muscle spasms.',
        'Surgery is considered when other care has not been enough, when '
            'a large curve limits daily life, when lung or nerve function '
            'is getting worse, or when standing upright is difficult.',
      ],
    ),
    EduSection(
      title: 'When to see a doctor',
      icon: Icons.local_hospital_outlined,
      summary: 'Do not wait if something looks or feels off.',
      points: [
        'You notice signs of scoliosis in yourself or in your child.',
        'Back pain has not improved after about a week of home care.',
        'Pain gets in the way of daily life or shoots down your legs.',
        'You have leg numbness or trouble breathing.',
        'Your back looks different from before.',
      ],
      note:
          'Finding a curve early makes it easier to prevent it from '
          'getting worse. Use the Referral tab to find a clinic.',
    ),
  ];

  static const List<EduSource> sources = [
    EduSource(
      'Mayo Clinic: Scoliosis, symptoms and causes',
      'https://www.mayoclinic.org/diseases-conditions/scoliosis/symptoms-causes/syc-20350716',
    ),
    EduSource(
      'healthdirect: Scoliosis, symptoms and treatment',
      'https://www.healthdirect.gov.au/conditions/back-and-spinal-disorders/scoliosis',
    ),
    EduSource(
      'Healthline: Scoliosis pain, back pain relief and symptoms',
      'https://www.healthline.com/health/scoliosis-pain',
    ),
    EduSource(
      'Hospital for Special Surgery: Scoliosis in adults',
      'https://www.hss.edu/health-library/conditions-and-treatments/scoliosis-in-adults',
    ),
  ];
}
