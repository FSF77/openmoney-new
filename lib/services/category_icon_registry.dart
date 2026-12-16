import 'package:flutter/material.dart';
import '../models/openmoney_models.dart';
import '../store/money_store.dart';
import '../ui/theme/liquid_glass.dart';

class CategoryIconItem {
  final String id;
  final String label;
  final String group;
  final IconData icon;
  final List<String> keywords;

  const CategoryIconItem({
    required this.id,
    required this.label,
    required this.group,
    required this.icon,
    this.keywords = const [],
  });
}

class CategoryColorOption {
  final String key;
  final String label;
  final Color lightColor;
  final Color darkColor;

  const CategoryColorOption({
    required this.key,
    required this.label,
    required this.lightColor,
    required this.darkColor,
  });

  Color colorFor(bool isDark) => isDark ? darkColor : lightColor;
}

class ResolvedCategoryVisual {
  final IconData icon;
  final Color color;
  final String? iconId;
  final String? colorKey;
  final bool isInherited;
  final bool isCustomized;

  const ResolvedCategoryVisual({
    required this.icon,
    required this.color,
    this.iconId,
    this.colorKey,
    this.isInherited = false,
    this.isCustomized = false,
  });
}

class CategoryIconRegistry {
  static const List<String> groups = [
    'Todos',
    'Alimentação',
    'Casa',
    'Transporte',
    'Saúde',
    'Compras',
    'Lazer',
    'Tecnologia',
    'Educação',
    'Finanças',
    'Família & Pessoal',
    'Outros',
  ];

  static const List<CategoryColorOption> colors = [
    CategoryColorOption(
      key: 'orange',
      label: 'Laranja',
      lightColor: Color(0xFFEA580C),
      darkColor: Color(0xFFFB923C),
    ),
    CategoryColorOption(
      key: 'amber',
      label: 'Âmbar',
      lightColor: Color(0xFFD97706),
      darkColor: Color(0xFFFBBF24),
    ),
    CategoryColorOption(
      key: 'emerald',
      label: 'Esmeralda',
      lightColor: Color(0xFF059669),
      darkColor: Color(0xFF34D399),
    ),
    CategoryColorOption(
      key: 'teal',
      label: 'Turquesa',
      lightColor: Color(0xFF0D9488),
      darkColor: Color(0xFF2DD4BF),
    ),
    CategoryColorOption(
      key: 'cyan',
      label: 'Ciano',
      lightColor: Color(0xFF0891B2),
      darkColor: Color(0xFF22D3EE),
    ),
    CategoryColorOption(
      key: 'sky',
      label: 'Azul Céu',
      lightColor: Color(0xFF0284C7),
      darkColor: Color(0xFF38BDF8),
    ),
    CategoryColorOption(
      key: 'blue',
      label: 'Azul',
      lightColor: Color(0xFF2563EB),
      darkColor: Color(0xFF60A5FA),
    ),
    CategoryColorOption(
      key: 'indigo',
      label: 'Índigo',
      lightColor: Color(0xFF4F46E5),
      darkColor: Color(0xFF818CF8),
    ),
    CategoryColorOption(
      key: 'violet',
      label: 'Violeta',
      lightColor: Color(0xFF7C3AED),
      darkColor: Color(0xFFA78BFA),
    ),
    CategoryColorOption(
      key: 'purple',
      label: 'Roxo',
      lightColor: Color(0xFF9333EA),
      darkColor: Color(0xFFC084FC),
    ),
    CategoryColorOption(
      key: 'pink',
      label: 'Rosa',
      lightColor: Color(0xFFDB2777),
      darkColor: Color(0xFFF472B6),
    ),
    CategoryColorOption(
      key: 'rose',
      label: 'Framboesa',
      lightColor: Color(0xFFE11D48),
      darkColor: Color(0xFFFB7185),
    ),
    CategoryColorOption(
      key: 'red',
      label: 'Vermelho',
      lightColor: Color(0xFFDC2626),
      darkColor: Color(0xFFF87171),
    ),
    CategoryColorOption(
      key: 'lime',
      label: 'Lima',
      lightColor: Color(0xFF65A30D),
      darkColor: Color(0xFFA3E635),
    ),
    CategoryColorOption(
      key: 'slate',
      label: 'Grafite',
      lightColor: Color(0xFF475569),
      darkColor: Color(0xFF94A3B8),
    ),
  ];

  static const List<CategoryIconItem> items = [
    // Alimentação
    CategoryIconItem(
      id: 'restaurant',
      label: 'Restaurante',
      group: 'Alimentação',
      icon: Icons.restaurant_rounded,
      keywords: ['alimentacao', 'comida', 'jantar', 'almoco', 'refeicao'],
    ),
    CategoryIconItem(
      id: 'shopping_cart',
      label: 'Mercado',
      group: 'Alimentação',
      icon: Icons.shopping_cart_rounded,
      keywords: ['supermercado', 'feira', 'hortifruti', 'compras mes'],
    ),
    CategoryIconItem(
      id: 'local_bar',
      label: 'Bares & Drinks',
      group: 'Alimentação',
      icon: Icons.local_bar_rounded,
      keywords: ['bar', 'bebida', 'cerveja', 'happy hour', 'pub'],
    ),
    CategoryIconItem(
      id: 'local_cafe',
      label: 'Café & Padaria',
      group: 'Alimentação',
      icon: Icons.local_cafe_rounded,
      keywords: ['cafe', 'padaria', 'lanche', 'cafeteria', 'bolo'],
    ),
    CategoryIconItem(
      id: 'fastfood',
      label: 'Lanches',
      group: 'Alimentação',
      icon: Icons.fastfood_rounded,
      keywords: ['lanche', 'hamburguer', 'snack', 'fast food'],
    ),
    CategoryIconItem(
      id: 'local_pizza',
      label: 'Pizza',
      group: 'Alimentação',
      icon: Icons.local_pizza_rounded,
      keywords: ['pizzaria', 'massa'],
    ),
    CategoryIconItem(
      id: 'delivery_dining',
      label: 'Delivery',
      group: 'Alimentação',
      icon: Icons.delivery_dining_rounded,
      keywords: ['ifood', 'rappi', 'entrega', 'pedido'],
    ),
    CategoryIconItem(
      id: 'bakery_dining',
      label: 'Confeitaria',
      group: 'Alimentação',
      icon: Icons.bakery_dining_rounded,
      keywords: ['doce', 'pao', 'croissant', 'padaria'],
    ),
    CategoryIconItem(
      id: 'lunch_dining',
      label: 'Almoço',
      group: 'Alimentação',
      icon: Icons.lunch_dining_rounded,
      keywords: ['almoco', 'refeicao', 'prato', 'vr', 'vale refeicao'],
    ),
    CategoryIconItem(
      id: 'dinner_dining',
      label: 'Jantar',
      group: 'Alimentação',
      icon: Icons.dinner_dining_rounded,
      keywords: ['jantar', 'massas', 'bistro', 'gastronomia'],
    ),
    CategoryIconItem(
      id: 'ramen_dining',
      label: 'Comida Oriental',
      group: 'Alimentação',
      icon: Icons.ramen_dining_rounded,
      keywords: ['oriental', 'japones', 'sushi', 'lamen', 'massa'],
    ),
    CategoryIconItem(
      id: 'icecream',
      label: 'Sorvete & Doces',
      group: 'Alimentação',
      icon: Icons.icecream_rounded,
      keywords: ['sorvete', 'acai', 'sobremesa', 'gelato'],
    ),
    CategoryIconItem(
      id: 'liquor',
      label: 'Bebidas & Vinhos',
      group: 'Alimentação',
      icon: Icons.liquor_rounded,
      keywords: ['vinho', 'bebida', 'adega', 'destilado'],
    ),
    CategoryIconItem(
      id: 'local_grocery_store',
      label: 'Feira & Hortifruti',
      group: 'Alimentação',
      icon: Icons.local_grocery_store_rounded,
      keywords: ['feira', 'hortifruti', 'sacolao', 'frutas', 'verduras'],
    ),
    CategoryIconItem(
      id: 'set_meal',
      label: 'Marmita & Refeições',
      group: 'Alimentação',
      icon: Icons.set_meal_rounded,
      keywords: ['marmita', 'quentinha', 'executivo', 'self service'],
    ),
    CategoryIconItem(
      id: 'coffee',
      label: 'Cafeteria',
      group: 'Alimentação',
      icon: Icons.coffee_rounded,
      keywords: ['cafe', 'espresso', 'cappuccino', 'starbucks'],
    ),

    // Casa
    CategoryIconItem(
      id: 'home',
      label: 'Casa',
      group: 'Casa',
      icon: Icons.home_rounded,
      keywords: ['moradia', 'lar', 'residencia', 'aluguel'],
    ),
    CategoryIconItem(
      id: 'apartment',
      label: 'Condomínio',
      group: 'Casa',
      icon: Icons.apartment_rounded,
      keywords: ['predio', 'apartamento', 'aluguel', 'sindico'],
    ),
    CategoryIconItem(
      id: 'bolt',
      label: 'Energia',
      group: 'Casa',
      icon: Icons.bolt_rounded,
      keywords: ['luz', 'eletricidade', 'energia eletrica', 'conta de luz'],
    ),
    CategoryIconItem(
      id: 'water_drop',
      label: 'Água',
      group: 'Casa',
      icon: Icons.water_drop_rounded,
      keywords: ['esgoto', 'saneamento', 'sabesp', 'conta de agua'],
    ),
    CategoryIconItem(
      id: 'local_fire_department',
      label: 'Gás',
      group: 'Casa',
      icon: Icons.local_fire_department_rounded,
      keywords: ['botijao', 'encanado', 'comgas'],
    ),
    CategoryIconItem(
      id: 'wifi',
      label: 'Internet',
      group: 'Casa',
      icon: Icons.wifi_rounded,
      keywords: ['fibra', 'banda larga', 'roteador', 'provedor'],
    ),
    CategoryIconItem(
      id: 'phone_android',
      label: 'Telefonia',
      group: 'Casa',
      icon: Icons.phone_android_rounded,
      keywords: ['celular', 'plano', 'vivo', 'claro', 'tim'],
    ),
    CategoryIconItem(
      id: 'tv',
      label: 'TV',
      group: 'Casa',
      icon: Icons.tv_rounded,
      keywords: ['televisao', 'cabo', 'smart tv'],
    ),
    CategoryIconItem(
      id: 'cleaning_services',
      label: 'Limpeza',
      group: 'Casa',
      icon: Icons.cleaning_services_rounded,
      keywords: ['diarista', 'faxina', 'lavanderia', 'produtos limpeza'],
    ),
    CategoryIconItem(
      id: 'handyman',
      label: 'Manutenção',
      group: 'Casa',
      icon: Icons.handyman_rounded,
      keywords: ['reforma', 'conserto', 'ferramenta', 'reparo'],
    ),
    CategoryIconItem(
      id: 'real_estate_agent',
      label: 'Imóvel & Aluguel',
      group: 'Casa',
      icon: Icons.real_estate_agent_rounded,
      keywords: ['aquisicao', 'imovel', 'aluguel', 'corretor', 'financiamento'],
    ),
    CategoryIconItem(
      id: 'key',
      label: 'Chaves & Contrato',
      group: 'Casa',
      icon: Icons.key_rounded,
      keywords: ['chave', 'financiamento', 'aluguel', 'chaveiro'],
    ),
    CategoryIconItem(
      id: 'weekend',
      label: 'Sala & Decoração',
      group: 'Casa',
      icon: Icons.weekend_rounded,
      keywords: ['decoracao', 'sala', 'sofa', 'estofado'],
    ),
    CategoryIconItem(
      id: 'yard',
      label: 'Jardim & Quintal',
      group: 'Casa',
      icon: Icons.yard_rounded,
      keywords: ['jardim', 'planta', 'paisagismo', 'quintal'],
    ),
    CategoryIconItem(
      id: 'local_laundry_service',
      label: 'Lavanderia',
      group: 'Casa',
      icon: Icons.local_laundry_service_rounded,
      keywords: ['lavanderia', 'maquina lavar', 'roupa'],
    ),
    CategoryIconItem(
      id: 'plumbing',
      label: 'Hidráulica',
      group: 'Casa',
      icon: Icons.plumbing_rounded,
      keywords: ['encanador', 'hidraulica', 'cano', 'torneira'],
    ),
    CategoryIconItem(
      id: 'electrical_services',
      label: 'Elétrica',
      group: 'Casa',
      icon: Icons.electrical_services_rounded,
      keywords: ['eletricista', 'tomada', 'fiacao', 'instalacao'],
    ),
    CategoryIconItem(
      id: 'security',
      label: 'Segurança & Alarme',
      group: 'Casa',
      icon: Icons.security_rounded,
      keywords: ['alarme', 'monitoramento', 'portaria', 'camera'],
    ),
    CategoryIconItem(
      id: 'light',
      label: 'Iluminação',
      group: 'Casa',
      icon: Icons.light_rounded,
      keywords: ['lampada', 'luminaria', 'iluminacao'],
    ),
    CategoryIconItem(
      id: 'bed',
      label: 'Quarto & Cama',
      group: 'Casa',
      icon: Icons.bed_rounded,
      keywords: ['colchao', 'enxoval', 'quarto', 'roupa de cama'],
    ),

    // Transporte
    CategoryIconItem(
      id: 'directions_car',
      label: 'Carro',
      group: 'Transporte',
      icon: Icons.directions_car_rounded,
      keywords: ['transporte', 'automovel', 'veiculo', 'uber', '99'],
    ),
    CategoryIconItem(
      id: 'local_gas_station',
      label: 'Combustível',
      group: 'Transporte',
      icon: Icons.local_gas_station_rounded,
      keywords: ['gasolina', 'etanol', 'diesel', 'posto', 'abastecimento'],
    ),
    CategoryIconItem(
      id: 'local_parking',
      label: 'Estacionamento',
      group: 'Transporte',
      icon: Icons.local_parking_rounded,
      keywords: ['garagem', 'valet', 'zona azul'],
    ),
    CategoryIconItem(
      id: 'toll',
      label: 'Pedágio',
      group: 'Transporte',
      icon: Icons.toll_rounded,
      keywords: ['sem parar', 'veloe', 'tag', 'rodovia'],
    ),
    CategoryIconItem(
      id: 'directions_bus',
      label: 'Transporte Público',
      group: 'Transporte',
      icon: Icons.directions_bus_rounded,
      keywords: ['onibus', 'metro', 'trem', 'passagem', 'bilhete unico'],
    ),
    CategoryIconItem(
      id: 'local_taxi',
      label: 'App / Táxi',
      group: 'Transporte',
      icon: Icons.local_taxi_rounded,
      keywords: ['uber', '99', 'taxi', 'corrida'],
    ),
    CategoryIconItem(
      id: 'two_wheeler',
      label: 'Moto / Bike',
      group: 'Transporte',
      icon: Icons.two_wheeler_rounded,
      keywords: ['motocicleta', 'bicicleta', 'scooter'],
    ),
    CategoryIconItem(
      id: 'car_repair',
      label: 'Oficina',
      group: 'Transporte',
      icon: Icons.car_repair_rounded,
      keywords: ['mecanico', 'revisao', 'pneu', 'lavagem'],
    ),
    CategoryIconItem(
      id: 'flight',
      label: 'Viagem',
      group: 'Transporte',
      icon: Icons.flight_rounded,
      keywords: ['aviao', 'passagem aerea', 'voo', 'aeroporto', 'ferias'],
    ),
    CategoryIconItem(
      id: 'hotel',
      label: 'Hospedagem',
      group: 'Transporte',
      icon: Icons.hotel_rounded,
      keywords: ['hotel', 'pousada', 'airbnb', 'viagem'],
    ),
    CategoryIconItem(
      id: 'pedal_bike',
      label: 'Bicicleta',
      group: 'Transporte',
      icon: Icons.pedal_bike_rounded,
      keywords: ['bike', 'bicicleta', 'ciclismo', 'patinete'],
    ),
    CategoryIconItem(
      id: 'train',
      label: 'Trem',
      group: 'Transporte',
      icon: Icons.train_rounded,
      keywords: ['trem', 'ferrovia', 'cptm', 'passagem'],
    ),
    CategoryIconItem(
      id: 'subway',
      label: 'Metrô',
      group: 'Transporte',
      icon: Icons.subway_rounded,
      keywords: ['metro', 'estacao', 'bilhete'],
    ),
    CategoryIconItem(
      id: 'directions_boat',
      label: 'Barco & Balsa',
      group: 'Transporte',
      icon: Icons.directions_boat_rounded,
      keywords: ['barco', 'balsa', 'ferry', 'travessia', 'cruzeiro'],
    ),
    CategoryIconItem(
      id: 'luggage',
      label: 'Bagagem & Malas',
      group: 'Transporte',
      icon: Icons.luggage_rounded,
      keywords: ['mala', 'bagagem', 'turismo', 'viagem'],
    ),
    CategoryIconItem(
      id: 'electric_car',
      label: 'Carro Elétrico',
      group: 'Transporte',
      icon: Icons.electric_car_rounded,
      keywords: ['eletrico', 'recarga', 'hibrido', 'ev'],
    ),
    CategoryIconItem(
      id: 'local_car_wash',
      label: 'Lava-Rápido',
      group: 'Transporte',
      icon: Icons.local_car_wash_rounded,
      keywords: ['lava rapido', 'lavagem', 'estetica automotiva'],
    ),
    CategoryIconItem(
      id: 'commute',
      label: 'Mobilidade',
      group: 'Transporte',
      icon: Icons.commute_rounded,
      keywords: ['mobilidade', 'deslocamento', 'trajeto'],
    ),

    // Saúde
    CategoryIconItem(
      id: 'medical_services',
      label: 'Saúde',
      group: 'Saúde',
      icon: Icons.medical_services_rounded,
      keywords: ['medico', 'consulta', 'clinica', 'hospital', 'plano'],
    ),
    CategoryIconItem(
      id: 'medication',
      label: 'Medicamentos',
      group: 'Saúde',
      icon: Icons.medication_rounded,
      keywords: ['farmacia', 'remedio', 'drogaria'],
    ),
    CategoryIconItem(
      id: 'favorite',
      label: 'Bem-estar',
      group: 'Saúde',
      icon: Icons.favorite_rounded,
      keywords: ['seguro de vida', 'cardiologia', 'coracao'],
    ),
    CategoryIconItem(
      id: 'psychology',
      label: 'Terapia',
      group: 'Saúde',
      icon: Icons.psychology_rounded,
      keywords: ['terapeuta', 'psicologo', 'saude mental'],
    ),
    CategoryIconItem(
      id: 'health_and_safety',
      label: 'Plano / Seguro',
      group: 'Saúde',
      icon: Icons.health_and_safety_rounded,
      keywords: ['plano de saude', 'convenio', 'odontologico'],
    ),
    CategoryIconItem(
      id: 'fitness_center',
      label: 'Academia',
      group: 'Saúde',
      icon: Icons.fitness_center_rounded,
      keywords: ['treino', 'musculacao', 'crossfit', 'personal', 'esporte'],
    ),
    CategoryIconItem(
      id: 'visibility',
      label: 'Ótica & Visão',
      group: 'Saúde',
      icon: Icons.visibility_rounded,
      keywords: ['otica', 'oculos', 'lente', 'oftalmologista'],
    ),
    CategoryIconItem(
      id: 'local_hospital',
      label: 'Hospital & Emergência',
      group: 'Saúde',
      icon: Icons.local_hospital_rounded,
      keywords: ['hospital', 'pronto socorro', 'internacao', 'emergencia'],
    ),
    CategoryIconItem(
      id: 'local_pharmacy',
      label: 'Farmácia',
      group: 'Saúde',
      icon: Icons.local_pharmacy_rounded,
      keywords: ['farmacia', 'drogaria', 'manipulacao'],
    ),
    CategoryIconItem(
      id: 'vaccines',
      label: 'Vacinas & Exames',
      group: 'Saúde',
      icon: Icons.vaccines_rounded,
      keywords: ['vacina', 'injecao', 'imunizacao'],
    ),
    CategoryIconItem(
      id: 'monitor_heart',
      label: 'Cardiologia & Check-up',
      group: 'Saúde',
      icon: Icons.monitor_heart_rounded,
      keywords: ['checkup', 'cardiologia', 'coracao', 'exame'],
    ),
    CategoryIconItem(
      id: 'self_improvement',
      label: 'Yoga & Meditação',
      group: 'Saúde',
      icon: Icons.self_improvement_rounded,
      keywords: ['yoga', 'pilates', 'meditacao', 'bem estar'],
    ),
    CategoryIconItem(
      id: 'healing',
      label: 'Fisioterapia & Curativos',
      group: 'Saúde',
      icon: Icons.healing_rounded,
      keywords: ['fisioterapia', 'curativo', 'ortopedia', 'odonto'],
    ),
    CategoryIconItem(
      id: 'biotech',
      label: 'Laboratório & Exames',
      group: 'Saúde',
      icon: Icons.biotech_rounded,
      keywords: ['laboratorio', 'exame sangue', 'analise clinica'],
    ),

    // Compras
    CategoryIconItem(
      id: 'shopping_bag',
      label: 'Compras',
      group: 'Compras',
      icon: Icons.shopping_bag_rounded,
      keywords: ['loja', 'shopping', 'varejo', 'presente'],
    ),
    CategoryIconItem(
      id: 'checkroom',
      label: 'Vestuário',
      group: 'Compras',
      icon: Icons.checkroom_rounded,
      keywords: ['roupa', 'calcado', 'sapato', 'moda'],
    ),
    CategoryIconItem(
      id: 'devices',
      label: 'Eletrônicos',
      group: 'Compras',
      icon: Icons.devices_rounded,
      keywords: ['informatica', 'notebook', 'celular', 'gadget'],
    ),
    CategoryIconItem(
      id: 'chair',
      label: 'Móveis',
      group: 'Compras',
      icon: Icons.chair_rounded,
      keywords: ['decoracao', 'sofa', 'casa'],
    ),
    CategoryIconItem(
      id: 'kitchen',
      label: 'Eletrodomésticos',
      group: 'Compras',
      icon: Icons.kitchen_rounded,
      keywords: ['geladeira', 'fogao', 'eletro'],
    ),
    CategoryIconItem(
      id: 'redeem',
      label: 'Presentes',
      group: 'Compras',
      icon: Icons.redeem_rounded,
      keywords: ['aniversario', 'mimo', 'cashback', 'premio'],
    ),
    CategoryIconItem(
      id: 'watch',
      label: 'Relógios & Acessórios',
      group: 'Compras',
      icon: Icons.watch_rounded,
      keywords: ['relogio', 'smartwatch', 'acessorio', 'pulseira'],
    ),
    CategoryIconItem(
      id: 'diamond',
      label: 'Joias & Luxo',
      group: 'Compras',
      icon: Icons.diamond_rounded,
      keywords: ['joia', 'alianca', 'ouro', 'luxo'],
    ),
    CategoryIconItem(
      id: 'headphones',
      label: 'Áudio & Fones',
      group: 'Compras',
      icon: Icons.headphones_rounded,
      keywords: ['fone', 'headphone', 'airpods', 'caixa som'],
    ),
    CategoryIconItem(
      id: 'photo_camera',
      label: 'Fotografia',
      group: 'Compras',
      icon: Icons.photo_camera_rounded,
      keywords: ['camera', 'foto', 'lente', 'impressao'],
    ),
    CategoryIconItem(
      id: 'local_mall',
      label: 'Shopping',
      group: 'Compras',
      icon: Icons.local_mall_rounded,
      keywords: ['shopping', 'sacola', 'varejo', 'departamento'],
    ),
    CategoryIconItem(
      id: 'local_shipping',
      label: 'Frete & Encomendas',
      group: 'Compras',
      icon: Icons.local_shipping_rounded,
      keywords: ['frete', 'correios', 'encomenda', 'entrega'],
    ),
    CategoryIconItem(
      id: 'toys',
      label: 'Brinquedos',
      group: 'Compras',
      icon: Icons.toys_rounded,
      keywords: ['brinquedo', 'crianca', 'presente', 'lego'],
    ),
    CategoryIconItem(
      id: 'dry_cleaning',
      label: 'Tinturaria & Roupas',
      group: 'Compras',
      icon: Icons.dry_cleaning_rounded,
      keywords: ['costura', 'alfaiate', 'tinturaria', 'camisa'],
    ),

    // Lazer
    CategoryIconItem(
      id: 'sports_esports',
      label: 'Games',
      group: 'Lazer',
      icon: Icons.sports_esports_rounded,
      keywords: ['videogame', 'jogo', 'nintendo', 'playstation', 'xbox', 'lazer'],
    ),
    CategoryIconItem(
      id: 'movie',
      label: 'Cinema & Teatro',
      group: 'Lazer',
      icon: Icons.movie_rounded,
      keywords: ['filme', 'ingresso', 'show', 'cultura'],
    ),
    CategoryIconItem(
      id: 'music_note',
      label: 'Música',
      group: 'Lazer',
      icon: Icons.music_note_rounded,
      keywords: ['spotify', 'show', 'instrumento', 'audio'],
    ),
    CategoryIconItem(
      id: 'celebration',
      label: 'Festas',
      group: 'Lazer',
      icon: Icons.celebration_rounded,
      keywords: ['evento', 'comemoracao', 'balada', 'aniversario'],
    ),
    CategoryIconItem(
      id: 'beach_access',
      label: 'Passeios',
      group: 'Lazer',
      icon: Icons.beach_access_rounded,
      keywords: ['praia', 'parque', 'diversao', 'lazer'],
    ),
    CategoryIconItem(
      id: 'sports_soccer',
      label: 'Esportes',
      group: 'Lazer',
      icon: Icons.sports_soccer_rounded,
      keywords: ['futebol', 'tenis', 'corrida', 'clube'],
    ),
    CategoryIconItem(
      id: 'hiking',
      label: 'Trilhas & Escotismo',
      group: 'Lazer',
      icon: Icons.hiking_rounded,
      keywords: ['escotismo', 'trilha', 'camping', 'acampamento', 'montanha'],
    ),
    CategoryIconItem(
      id: 'park',
      label: 'Parques & Natureza',
      group: 'Lazer',
      icon: Icons.park_rounded,
      keywords: ['parque', 'natureza', 'bosque', 'piquenique'],
    ),
    CategoryIconItem(
      id: 'theater_comedy',
      label: 'Teatro & Stand-up',
      group: 'Lazer',
      icon: Icons.theater_comedy_rounded,
      keywords: ['teatro', 'comedia', 'standup', 'peca'],
    ),
    CategoryIconItem(
      id: 'stadium',
      label: 'Estádio & Shows',
      group: 'Lazer',
      icon: Icons.stadium_rounded,
      keywords: ['estadio', 'arena', 'show', 'jogo', 'ingresso'],
    ),
    CategoryIconItem(
      id: 'palette',
      label: 'Arte & Hobbies',
      group: 'Lazer',
      icon: Icons.palette_rounded,
      keywords: ['arte', 'pintura', 'desenho', 'artesanato', 'hobby'],
    ),
    CategoryIconItem(
      id: 'pool',
      label: 'Natação & Piscina',
      group: 'Lazer',
      icon: Icons.pool_rounded,
      keywords: ['natacao', 'piscina', 'clube', 'praia'],
    ),
    CategoryIconItem(
      id: 'directions_run',
      label: 'Corrida',
      group: 'Lazer',
      icon: Icons.directions_run_rounded,
      keywords: ['corrida', 'maratona', 'caminhada', 'atletismo'],
    ),
    CategoryIconItem(
      id: 'sailing',
      label: 'Náutica',
      group: 'Lazer',
      icon: Icons.sailing_rounded,
      keywords: ['vela', 'lancha', 'marina', 'lago'],
    ),
    CategoryIconItem(
      id: 'nightlife',
      label: 'Vida Noturna',
      group: 'Lazer',
      icon: Icons.nightlife_rounded,
      keywords: ['balada', 'clube', 'drinks', 'noite'],
    ),

    // Tecnologia & Assinaturas
    CategoryIconItem(
      id: 'subscriptions',
      label: 'Assinaturas',
      group: 'Tecnologia',
      icon: Icons.subscriptions_rounded,
      keywords: ['recorrente', 'mensalidade', 'streaming', 'servicos'],
    ),
    CategoryIconItem(
      id: 'smart_display',
      label: 'Streaming',
      group: 'Tecnologia',
      icon: Icons.smart_display_rounded,
      keywords: ['netflix', 'youtube', 'disney', 'prime', 'hbo'],
    ),
    CategoryIconItem(
      id: 'auto_awesome',
      label: 'IA & Apps',
      group: 'Tecnologia',
      icon: Icons.auto_awesome_rounded,
      keywords: ['inteligencia artificial', 'chatgpt', 'gemini', 'claude'],
    ),
    CategoryIconItem(
      id: 'cloud',
      label: 'Nuvem & Software',
      group: 'Tecnologia',
      icon: Icons.cloud_rounded,
      keywords: ['icloud', 'google one', 'dropbox', 'software', 'saas'],
    ),
    CategoryIconItem(
      id: 'language',
      label: 'Sites & Domínios',
      group: 'Tecnologia',
      icon: Icons.language_rounded,
      keywords: ['web', 'hospedagem', 'dominio', 'servidor'],
    ),
    CategoryIconItem(
      id: 'laptop_mac',
      label: 'Computador',
      group: 'Tecnologia',
      icon: Icons.laptop_mac_rounded,
      keywords: ['apple', 'mac', 'microsoft', 'pc'],
    ),
    CategoryIconItem(
      id: 'smartphone',
      label: 'Smartphone',
      group: 'Tecnologia',
      icon: Icons.smartphone_rounded,
      keywords: ['iphone', 'android', 'celular', 'app'],
    ),
    CategoryIconItem(
      id: 'router',
      label: 'Roteador & Rede',
      group: 'Tecnologia',
      icon: Icons.router_rounded,
      keywords: ['rede', 'modem', 'roteador', 'switch'],
    ),
    CategoryIconItem(
      id: 'memory',
      label: 'Hardware & Peças',
      group: 'Tecnologia',
      icon: Icons.memory_rounded,
      keywords: ['ssd', 'memoria', 'placa', 'cpu', 'upgrade'],
    ),
    CategoryIconItem(
      id: 'code',
      label: 'Desenvolvimento & Dev',
      group: 'Tecnologia',
      icon: Icons.code_rounded,
      keywords: ['programacao', 'github', 'api', 'dev', 'software'],
    ),
    CategoryIconItem(
      id: 'print',
      label: 'Impressão & Papelaria',
      group: 'Tecnologia',
      icon: Icons.print_rounded,
      keywords: ['impressora', 'toner', 'cartucho', 'grafica'],
    ),
    CategoryIconItem(
      id: 'vpn_key',
      label: 'Segurança Digital & VPN',
      group: 'Tecnologia',
      icon: Icons.vpn_key_rounded,
      keywords: ['vpn', '1password', 'antivirus', 'certificado'],
    ),
    CategoryIconItem(
      id: 'podcasts',
      label: 'Podcasts & Mídia',
      group: 'Tecnologia',
      icon: Icons.podcasts_rounded,
      keywords: ['podcast', 'radio', 'audio', 'streaming'],
    ),
    CategoryIconItem(
      id: 'videogame_asset',
      label: 'Console & Acessórios',
      group: 'Tecnologia',
      icon: Icons.videogame_asset_rounded,
      keywords: ['controle', 'console', 'joystick', 'steam'],
    ),

    // Educação
    CategoryIconItem(
      id: 'school',
      label: 'Educação',
      group: 'Educação',
      icon: Icons.school_rounded,
      keywords: ['escola', 'faculdade', 'universidade', 'mensalidade'],
    ),
    CategoryIconItem(
      id: 'menu_book',
      label: 'Livros & Cursos',
      group: 'Educação',
      icon: Icons.menu_book_rounded,
      keywords: ['curso', 'livro', 'apostila', 'treinamento', 'ingles'],
    ),
    CategoryIconItem(
      id: 'auto_stories',
      label: 'Leitura & Estudos',
      group: 'Educação',
      icon: Icons.auto_stories_rounded,
      keywords: ['revista', 'jornal', 'ebook', 'kindle', 'leitura'],
    ),
    CategoryIconItem(
      id: 'edit',
      label: 'Material Escolar & Papelaria',
      group: 'Educação',
      icon: Icons.edit_rounded,
      keywords: ['papelaria', 'caderno', 'caneta', 'material escolar'],
    ),
    CategoryIconItem(
      id: 'science',
      label: 'Ciências & Pesquisa',
      group: 'Educação',
      icon: Icons.science_rounded,
      keywords: ['pesquisa', 'laboratorio', 'ciencia', 'pos graduacao'],
    ),
    CategoryIconItem(
      id: 'translate',
      label: 'Idiomas',
      group: 'Educação',
      icon: Icons.translate_rounded,
      keywords: ['ingles', 'espanhol', 'idiomas', 'traducao'],
    ),
    CategoryIconItem(
      id: 'calculate',
      label: 'Matemática & Contabilidade',
      group: 'Educação',
      icon: Icons.calculate_rounded,
      keywords: ['matematica', 'contabilidade', 'aula particular', 'reforco'],
    ),
    CategoryIconItem(
      id: 'architecture',
      label: 'Design & Engenharia',
      group: 'Educação',
      icon: Icons.architecture_rounded,
      keywords: ['arquitetura', 'engenharia', 'design', 'projeto'],
    ),
    CategoryIconItem(
      id: 'backpack',
      label: 'Mochila & Escola',
      group: 'Educação',
      icon: Icons.backpack_rounded,
      keywords: ['mochila', 'colegio', 'uniforme', 'merenda'],
    ),

    // Finanças & Receitas
    CategoryIconItem(
      id: 'payments',
      label: 'Salário / Renda',
      group: 'Finanças',
      icon: Icons.payments_rounded,
      keywords: ['salario', 'renda', 'pagamento', 'pro-labore', 'dinheiro'],
    ),
    CategoryIconItem(
      id: 'account_balance',
      label: 'Banco & Impostos',
      group: 'Finanças',
      icon: Icons.account_balance_rounded,
      keywords: ['imposto', 'taxa', 'tarifa', 'tributo', 'governo', 'iptu', 'ipva'],
    ),
    CategoryIconItem(
      id: 'account_balance_wallet',
      label: 'Carteira',
      group: 'Finanças',
      icon: Icons.account_balance_wallet_rounded,
      keywords: ['outras rendas', 'beneficio', 'vale', 'reembolso'],
    ),
    CategoryIconItem(
      id: 'savings',
      label: 'Poupança / Aportes',
      group: 'Finanças',
      icon: Icons.savings_rounded,
      keywords: ['investimento', 'reserva', 'caixinha', 'cofrinho'],
    ),
    CategoryIconItem(
      id: 'trending_up',
      label: 'Investimentos',
      group: 'Finanças',
      icon: Icons.trending_up_rounded,
      keywords: ['acoes', 'renda fixa', 'fii', 'cripto', 'aporte'],
    ),
    CategoryIconItem(
      id: 'show_chart',
      label: 'Rendimentos',
      group: 'Finanças',
      icon: Icons.show_chart_rounded,
      keywords: ['dividendos', 'juros', 'lucro', 'jcp'],
    ),
    CategoryIconItem(
      id: 'storefront',
      label: 'Vendas & Negócios',
      group: 'Finanças',
      icon: Icons.storefront_rounded,
      keywords: ['venda', 'comercio', 'loja', 'freelance'],
    ),
    CategoryIconItem(
      id: 'work',
      label: 'Trabalho / Serviços',
      group: 'Finanças',
      icon: Icons.work_rounded,
      keywords: ['servico', 'freela', 'consultoria', 'honorarios', 'pj'],
    ),
    CategoryIconItem(
      id: 'receipt_long',
      label: 'Contas & Boletos',
      group: 'Finanças',
      icon: Icons.receipt_long_rounded,
      keywords: ['fatura', 'boleto', 'nota fiscal', 'recibo'],
    ),
    CategoryIconItem(
      id: 'credit_card',
      label: 'Cartão',
      group: 'Finanças',
      icon: Icons.credit_card_rounded,
      keywords: ['anuidade', 'parcela', 'credito'],
    ),
    CategoryIconItem(
      id: 'gavel',
      label: 'Multas & Documentos',
      group: 'Finanças',
      icon: Icons.gavel_rounded,
      keywords: ['multa', 'documentacao', 'cartorio', 'advogado'],
    ),
    CategoryIconItem(
      id: 'swap_horiz',
      label: 'Transferência',
      group: 'Finanças',
      icon: Icons.swap_horiz_rounded,
      keywords: ['pix', 'ted', 'doc', 'movimentacao'],
    ),
    CategoryIconItem(
      id: 'currency_bitcoin',
      label: 'Criptomoedas',
      group: 'Finanças',
      icon: Icons.currency_bitcoin_rounded,
      keywords: ['bitcoin', 'cripto', 'crypto', 'ethereum', 'exchange'],
    ),
    CategoryIconItem(
      id: 'currency_exchange',
      label: 'Câmbio & Moedas',
      group: 'Finanças',
      icon: Icons.currency_exchange_rounded,
      keywords: ['cambio', 'dolar', 'euro', 'troca moeda', 'wise'],
    ),
    CategoryIconItem(
      id: 'trending_down',
      label: 'Prejuízo & Queda',
      group: 'Finanças',
      icon: Icons.trending_down_rounded,
      keywords: ['prejuizo', 'perda', 'desvalorizacao', 'resgate'],
    ),
    CategoryIconItem(
      id: 'percent',
      label: 'Juros & Taxas',
      group: 'Finanças',
      icon: Icons.percent_rounded,
      keywords: ['juros', 'iof', 'desconto', 'taxa', 'cashback'],
    ),
    CategoryIconItem(
      id: 'pie_chart',
      label: 'Carteira & Alocação',
      group: 'Finanças',
      icon: Icons.pie_chart_rounded,
      keywords: ['carteira', 'patrimonio', 'alocacao', 'capitalizacao'],
    ),
    CategoryIconItem(
      id: 'request_quote',
      label: 'Empréstimos & Orçamento',
      group: 'Finanças',
      icon: Icons.request_quote_rounded,
      keywords: ['emprestimo', 'financiamento', 'consorcio', 'orcamento'],
    ),
    CategoryIconItem(
      id: 'monetization_on',
      label: 'Lucros & Bônus',
      group: 'Finanças',
      icon: Icons.monetization_on_rounded,
      keywords: ['lucro', 'bonus', 'plr', 'comissao', 'distribuicao'],
    ),
    CategoryIconItem(
      id: 'paid',
      label: 'Pagamentos & Recebimentos',
      group: 'Finanças',
      icon: Icons.paid_rounded,
      keywords: ['pagamento', 'recebimento', 'liquido', 'reembolso'],
    ),
    CategoryIconItem(
      id: 'assured_workload',
      label: 'Previdência & Patrimônio',
      group: 'Finanças',
      icon: Icons.assured_workload_rounded,
      keywords: ['previdencia', 'aposentadoria', 'pgbl', 'vgbl', 'inss'],
    ),
    CategoryIconItem(
      id: 'description',
      label: 'Contratos & IR',
      group: 'Finanças',
      icon: Icons.description_rounded,
      keywords: ['irpf', 'irrf', 'das', 'mei', 'declaracao'],
    ),

    // Família & Pessoal
    CategoryIconItem(
      id: 'family_restroom',
      label: 'Família',
      group: 'Família & Pessoal',
      icon: Icons.family_restroom_rounded,
      keywords: ['filhos', 'crianca', 'casa', 'mesada'],
    ),
    CategoryIconItem(
      id: 'child_care',
      label: 'Crianças & Bebê',
      group: 'Família & Pessoal',
      icon: Icons.child_care_rounded,
      keywords: ['bebe', 'fralda', 'creche', 'brinquedo'],
    ),
    CategoryIconItem(
      id: 'pets',
      label: 'Pets',
      group: 'Família & Pessoal',
      icon: Icons.pets_rounded,
      keywords: ['cachorro', 'gato', 'racao', 'veterinario', 'petshop'],
    ),
    CategoryIconItem(
      id: 'spa',
      label: 'Cuidados Pessoais',
      group: 'Família & Pessoal',
      icon: Icons.spa_rounded,
      keywords: ['beleza', 'estetica', 'perfumaria', 'autocuidado'],
    ),
    CategoryIconItem(
      id: 'content_cut',
      label: 'Salão & Barbearia',
      group: 'Família & Pessoal',
      icon: Icons.content_cut_rounded,
      keywords: ['cabelo', 'cabeleireiro', 'barbeiro', 'manicure'],
    ),
    CategoryIconItem(
      id: 'volunteer_activism',
      label: 'Doações',
      group: 'Família & Pessoal',
      icon: Icons.volunteer_activism_rounded,
      keywords: ['caridade', 'dizimo', 'oferta', 'ong', 'ajuda'],
    ),
    CategoryIconItem(
      id: 'person',
      label: 'Pessoal',
      group: 'Família & Pessoal',
      icon: Icons.person_rounded,
      keywords: ['pessoal', 'individual', 'mesada'],
    ),
    CategoryIconItem(
      id: 'groups',
      label: 'Grupo & Amigos',
      group: 'Família & Pessoal',
      icon: Icons.groups_rounded,
      keywords: ['amigos', 'racha', 'rateio', 'outras pessoas'],
    ),
    CategoryIconItem(
      id: 'elderly',
      label: 'Pais & Idosos',
      group: 'Família & Pessoal',
      icon: Icons.elderly_rounded,
      keywords: ['pais', 'avos', 'idoso', 'cuidador'],
    ),
    CategoryIconItem(
      id: 'cake',
      label: 'Aniversários',
      group: 'Família & Pessoal',
      icon: Icons.cake_rounded,
      keywords: ['aniversario', 'bolo', 'festa', 'comemoracao'],
    ),
    CategoryIconItem(
      id: 'card_giftcard',
      label: 'Vale-Presente',
      group: 'Família & Pessoal',
      icon: Icons.card_giftcard_rounded,
      keywords: ['gift card', 'vale presente', 'cartao presente'],
    ),
    CategoryIconItem(
      id: 'church',
      label: 'Religião & Comunidade',
      group: 'Família & Pessoal',
      icon: Icons.church_rounded,
      keywords: ['igreja', 'dizimo', 'comunidade', 'templo'],
    ),
    CategoryIconItem(
      id: 'face',
      label: 'Estética & Rosto',
      group: 'Família & Pessoal',
      icon: Icons.face_rounded,
      keywords: ['cosmeticos', 'skincare', 'maquiagem', 'perfume'],
    ),

    // Outros
    CategoryIconItem(
      id: 'shield',
      label: 'Seguros',
      group: 'Outros',
      icon: Icons.shield_rounded,
      keywords: ['seguro', 'protecao', 'auto', 'residencial'],
    ),
    CategoryIconItem(
      id: 'star',
      label: 'Favoritos / Especiais',
      group: 'Outros',
      icon: Icons.star_rounded,
      keywords: ['destaque', 'importante', 'meta'],
    ),
    CategoryIconItem(
      id: 'build',
      label: 'Serviços Gerais',
      group: 'Outros',
      icon: Icons.build_rounded,
      keywords: ['ferramenta', 'tecnico', 'suporte'],
    ),
    CategoryIconItem(
      id: 'label_outline',
      label: 'Outros',
      group: 'Outros',
      icon: Icons.label_outline_rounded,
      keywords: ['diversos', 'geral', 'sem categoria'],
    ),
    CategoryIconItem(
      id: 'tune',
      label: 'Ajustes & Configurações',
      group: 'Outros',
      icon: Icons.tune_rounded,
      keywords: ['ajuste', 'acerto', 'diferenca', 'saldo'],
    ),
    CategoryIconItem(
      id: 'category',
      label: 'Categorias Diversas',
      group: 'Outros',
      icon: Icons.category_rounded,
      keywords: ['diversos', 'variados', 'geral'],
    ),
    CategoryIconItem(
      id: 'flag',
      label: 'Metas & Marcos',
      group: 'Outros',
      icon: Icons.flag_rounded,
      keywords: ['meta', 'objetivo', 'marco', 'plano'],
    ),
    CategoryIconItem(
      id: 'event',
      label: 'Eventos & Agenda',
      group: 'Outros',
      icon: Icons.event_rounded,
      keywords: ['evento', 'compromisso', 'agenda'],
    ),
    CategoryIconItem(
      id: 'inventory_2',
      label: 'Estoque & Caixa',
      group: 'Outros',
      icon: Icons.inventory_2_rounded,
      keywords: ['estoque', 'caixa', 'arquivo', 'mudanca'],
    ),
    CategoryIconItem(
      id: 'eco',
      label: 'Sustentabilidade',
      group: 'Outros',
      icon: Icons.eco_rounded,
      keywords: ['sustentavel', 'reciclagem', 'solar', 'verde'],
    ),
    CategoryIconItem(
      id: 'lightbulb',
      label: 'Ideias & Projetos',
      group: 'Outros',
      icon: Icons.lightbulb_rounded,
      keywords: ['projeto', 'ideia', 'inovacao'],
    ),
    CategoryIconItem(
      id: 'rocket_launch',
      label: 'Projetos & Metas',
      group: 'Outros',
      icon: Icons.rocket_launch_rounded,
      keywords: ['lancamento', 'startup', 'meta'],
    ),
  ];

  static final Map<String, CategoryIconItem> _iconById = {
    for (final item in items) item.id: item,
  };

  static final Map<String, CategoryColorOption> _colorByKey = {
    for (final c in colors) c.key: c,
  };

  static CategoryIconItem? findIconById(String? id) {
    if (id == null || id.trim().isEmpty) return null;
    return _iconById[id.trim()];
  }

  static CategoryColorOption? findColorByKey(String? key) {
    if (key == null || key.trim().isEmpty) return null;
    return _colorByKey[key.trim()];
  }

  static List<CategoryIconItem> searchIcons(String query, {String? group}) {
    final normQuery = removeDiacritics(query).trim().toLowerCase();
    final filterGroup = (group != null && group.isNotEmpty && group != 'Todos')
        ? group
        : null;

    return items.where((item) {
      if (filterGroup != null && item.group != filterGroup) return false;
      if (normQuery.isEmpty) return true;
      final normLabel = removeDiacritics(item.label).toLowerCase();
      final normGroup = removeDiacritics(item.group).toLowerCase();
      if (normLabel.contains(normQuery) ||
          normGroup.contains(normQuery) ||
          item.id.toLowerCase().contains(normQuery)) {
        return true;
      }
      for (final kw in item.keywords) {
        if (removeDiacritics(kw).toLowerCase().contains(normQuery)) {
          return true;
        }
      }
      return false;
    }).toList();
  }

  static ({String iconId, String colorKey}) suggestForName(
    String name, {
    String type = 'Despesa',
  }) {
    final norm = removeDiacritics(name).trim().toLowerCase();
    if (norm.isEmpty) {
      return type == 'Receita'
          ? (iconId: 'trending_up', colorKey: 'emerald')
          : (iconId: 'label_outline', colorKey: 'slate');
    }

    if (norm.contains('transferencia')) {
      return (iconId: 'swap_horiz', colorKey: 'sky');
    }

    // Regras semânticas em português (correspondência exata ou por palavra-chave)
    if (norm.contains('mercado') || norm.contains('supermercado') || norm.contains('hortifruti')) {
      return (iconId: 'shopping_cart', colorKey: 'orange');
    }
    if (norm.contains('bar') || norm.contains('bebida') || norm.contains('cerveja')) {
      return (iconId: 'local_bar', colorKey: 'orange');
    }
    if (norm.contains('cafe') || norm.contains('padaria') || norm.contains('lanche')) {
      return (iconId: 'local_cafe', colorKey: 'orange');
    }
    if (norm.contains('delivery') || norm.contains('ifood')) {
      return (iconId: 'delivery_dining', colorKey: 'orange');
    }
    if (norm.contains('alimenta') || norm.contains('restaurante') || norm.contains('comida')) {
      return (iconId: 'restaurant', colorKey: 'orange');
    }

    if (norm.contains('streaming') || norm.contains('netflix') || norm.contains('youtube')) {
      return (iconId: 'smart_display', colorKey: 'violet');
    }
    if (norm.contains('assinatura') || norm.contains('servico')) {
      if (norm.contains('prestacao')) {
        return (iconId: 'work', colorKey: 'lime');
      }
      return (iconId: 'subscriptions', colorKey: 'violet');
    }
    if (norm == 'ia' || norm.contains('inteligencia artificial')) {
      return (iconId: 'auto_awesome', colorKey: 'violet');
    }
    if (norm.contains('site') || norm.contains('dominio')) {
      return (iconId: 'language', colorKey: 'violet');
    }
    if (norm.contains('software') || norm.contains('nuvem')) {
      return (iconId: 'cloud', colorKey: 'violet');
    }

    if (norm.contains('agua') || norm.contains('esgoto')) {
      return (iconId: 'water_drop', colorKey: 'sky');
    }
    if (norm.contains('eletric') || norm.contains('energia') || norm.contains('luz')) {
      return (iconId: 'bolt', colorKey: 'amber');
    }
    if (norm == 'gas' || norm.contains(' gas')) {
      return (iconId: 'local_fire_department', colorKey: 'orange');
    }
    if (norm.contains('internet') || norm.contains('wifi')) {
      return (iconId: 'wifi', colorKey: 'sky');
    }
    if (norm.contains('telefon') || norm.contains('celular')) {
      return (iconId: 'phone_android', colorKey: 'sky');
    }
    if (norm == 'tv' || norm.contains('televis')) {
      return (iconId: 'tv', colorKey: 'sky');
    }
    if (norm.contains('condominio') || norm.contains('aluguel')) {
      return (iconId: 'apartment', colorKey: 'sky');
    }
    if (norm.contains('casa') || norm.contains('moradia')) {
      return (iconId: 'home', colorKey: 'sky');
    }

    if (norm.contains('combustivel') || norm.contains('gasolina') || norm.contains('posto')) {
      return (iconId: 'local_gas_station', colorKey: 'blue');
    }
    if (norm.contains('estacionamento') || norm.contains('pedagio')) {
      return (iconId: 'local_parking', colorKey: 'blue');
    }
    if (norm.contains('metro') || norm.contains('onibus') || norm.contains('taxi') || norm.contains('uber')) {
      return (iconId: 'directions_bus', colorKey: 'blue');
    }
    if (norm.contains('transporte') || norm.contains('automove') || norm.contains('carro') || norm.contains('veiculo')) {
      return (iconId: 'directions_car', colorKey: 'blue');
    }

    if (norm.contains('viagem') || norm.contains('voo') || norm.contains('passagem')) {
      return (iconId: 'flight', colorKey: 'teal');
    }
    if (norm.contains('hotel') || norm.contains('hospedagem')) {
      return (iconId: 'hotel', colorKey: 'teal');
    }

    if (norm.contains('medicamento') || norm.contains('farmacia') || norm.contains('remedio')) {
      return (iconId: 'medication', colorKey: 'red');
    }
    if (norm.contains('terapeuta') || norm.contains('psicolog')) {
      return (iconId: 'psychology', colorKey: 'red');
    }
    if (norm.contains('saude') || norm.contains('medico') || norm.contains('hospital') || norm.contains('dentista')) {
      return (iconId: 'medical_services', colorKey: 'red');
    }

    if (norm.contains('academia') || norm.contains('fitness') || norm.contains('treino')) {
      return (iconId: 'fitness_center', colorKey: 'cyan');
    }
    if (norm.contains('cinema') || norm.contains('teatro') || norm.contains('filme')) {
      return (iconId: 'movie', colorKey: 'cyan');
    }
    if (norm.contains('game') || norm.contains('jogo') || norm.contains('lazer') || norm.contains('nintendo')) {
      return (iconId: 'sports_esports', colorKey: 'cyan');
    }
    if (norm.contains('musica')) {
      return (iconId: 'music_note', colorKey: 'cyan');
    }

    if (norm.contains('eletronico') || norm.contains('informatica')) {
      return (iconId: 'devices', colorKey: 'pink');
    }
    if (norm.contains('movei') || norm.contains('movel')) {
      return (iconId: 'chair', colorKey: 'pink');
    }
    if (norm.contains('eletrodomestico')) {
      return (iconId: 'kitchen', colorKey: 'pink');
    }
    if (norm.contains('roupa') || norm.contains('vestuario')) {
      return (iconId: 'checkroom', colorKey: 'pink');
    }
    if (norm.contains('compra')) {
      return (iconId: 'shopping_bag', colorKey: 'pink');
    }

    if (norm.contains('cuidado') || norm.contains('beleza') || norm.contains('salao')) {
      return (iconId: 'spa', colorKey: 'rose');
    }
    if (norm.contains('educa') || norm.contains('escola') || norm.contains('faculdade') || norm.contains('curso')) {
      return (iconId: 'school', colorKey: 'indigo');
    }
    if (norm.contains('livro')) {
      return (iconId: 'menu_book', colorKey: 'indigo');
    }
    if (norm.contains('familia') || norm.contains('filho')) {
      return (iconId: 'family_restroom', colorKey: 'amber');
    }
    if (norm.contains('pet') || norm.contains('cachorro') || norm.contains('gato') || norm.contains('veterin')) {
      return (iconId: 'pets', colorKey: 'amber');
    }
    if (norm.contains('festa')) {
      return (iconId: 'celebration', colorKey: 'purple');
    }
    if (norm.contains('presente')) {
      return (iconId: 'redeem', colorKey: 'purple');
    }
    if (norm.contains('doacao')) {
      return (iconId: 'volunteer_activism', colorKey: 'rose');
    }
    if (norm.contains('multa') || norm.contains('documenta')) {
      return (iconId: 'gavel', colorKey: 'slate');
    }
    if (norm.contains('imposto') || norm.contains('taxa') || norm.contains('iptu')) {
      return (iconId: 'account_balance', colorKey: 'slate');
    }
    if (norm.contains('seguro')) {
      return (iconId: 'shield', colorKey: 'blue');
    }
    if (norm.contains('otica') || norm.contains('oculos')) {
      return (iconId: 'visibility', colorKey: 'red');
    }
    if (norm.contains('escotismo') || norm.contains('camping') || norm.contains('trilha')) {
      return (iconId: 'hiking', colorKey: 'cyan');
    }
    if (norm.contains('lavanderia')) {
      return (iconId: 'local_laundry_service', colorKey: 'sky');
    }
    if (norm.contains('emprestimo')) {
      return (iconId: 'request_quote', colorKey: 'amber');
    }
    if (norm.contains('cripto') || norm.contains('bitcoin')) {
      return (iconId: 'currency_bitcoin', colorKey: 'teal');
    }
    if (norm.contains('troca moeda') || norm.contains('cambio')) {
      return (iconId: 'currency_exchange', colorKey: 'slate');
    }
    if (norm.contains('previdencia')) {
      return (iconId: 'assured_workload', colorKey: 'teal');
    }

    // Receitas / Investimentos
    if (norm.contains('cashback')) {
      return (iconId: 'redeem', colorKey: 'emerald');
    }
    if (norm.contains('rendimento') || norm.contains('dividendo')) {
      return (iconId: 'show_chart', colorKey: 'emerald');
    }
    if (norm.contains('investimento')) {
      return type == 'Receita'
          ? (iconId: 'trending_up', colorKey: 'teal')
          : (iconId: 'savings', colorKey: 'teal');
    }
    if (norm.contains('outras rendas') || norm.contains('beneficio') || norm.contains('reembolso')) {
      return (iconId: 'account_balance_wallet', colorKey: 'lime');
    }
    if (norm.contains('renda') || norm.contains('salario') || norm.contains('pro-labore') || norm.contains('lucro')) {
      return (iconId: 'payments', colorKey: 'emerald');
    }
    if (norm.contains('venda')) {
      return (iconId: 'storefront', colorKey: 'amber');
    }

    return type == 'Receita'
        ? (iconId: 'trending_up', colorKey: 'emerald')
        : (iconId: 'label_outline', colorKey: 'slate');
  }

  static ResolvedCategoryVisual resolve({
    CategoryItem? category,
    CategoryItem? parentCategory,
    String? rawPath,
    String? fallbackType,
    bool isDark = false,
    bool isTransfer = false,
  }) {
    final effectivePath = rawPath ?? category?.path ?? '';
    final normPath = removeDiacritics(effectivePath).trim().toLowerCase();

    if (isTransfer ||
        effectivePath.startsWith('xfer:') ||
        normPath.contains('transferencia')) {
      final col = findColorByKey('sky')!.colorFor(isDark);
      return ResolvedCategoryVisual(
        icon: Icons.swap_horiz_rounded,
        color: col,
        iconId: 'swap_horiz',
        colorKey: 'sky',
      );
    }

    final effectiveType = category?.type ?? fallbackType ?? 'Despesa';

    // Subcategoria: herda do pai por padrão, podendo sobrescrever icon e/ou color
    final isSub = (category?.parent != null && category!.parent!.isNotEmpty) ||
        (category == null && effectivePath.contains(kCategorySep));

    if (isSub) {
      final parentName = category?.parent ??
          effectivePath.split(kCategorySep).first.trim();
      final parentVisual = resolve(
        category: parentCategory,
        rawPath: parentName,
        fallbackType: effectiveType,
        isDark: isDark,
      );

      final customIcon = findIconById(category?.icon);
      final customColor = findColorByKey(category?.color);

      return ResolvedCategoryVisual(
        icon: customIcon?.icon ?? parentVisual.icon,
        color: customColor?.colorFor(isDark) ?? parentVisual.color,
        iconId: customIcon?.id ?? parentVisual.iconId,
        colorKey: customColor?.key ?? parentVisual.colorKey,
        isInherited: customIcon == null && customColor == null,
        isCustomized: customIcon != null || customColor != null,
      );
    }

    // Categoria principal (ou caminho avulso sem pai)
    final nameForSuggest = category?.name ?? effectivePath;
    final suggestion = suggestForName(nameForSuggest, type: effectiveType);
    final explicitIcon = findIconById(category?.icon);
    final explicitColor = findColorByKey(category?.color);

    final resolvedIconItem =
        explicitIcon ?? findIconById(suggestion.iconId) ?? items.last;
    final resolvedColorOpt =
        explicitColor ?? findColorByKey(suggestion.colorKey) ?? colors.last;

    return ResolvedCategoryVisual(
      icon: resolvedIconItem.icon,
      color: resolvedColorOpt.colorFor(isDark),
      iconId: resolvedIconItem.id,
      colorKey: resolvedColorOpt.key,
      isInherited: false,
      isCustomized: explicitIcon != null || explicitColor != null,
    );
  }

  static ResolvedCategoryVisual resolveForStore(
    MoneyStore store,
    String catPath, {
    required bool isDark,
    String? fallbackType,
    bool isTransfer = false,
  }) {
    final cat = store.categoryByPath(catPath);
    CategoryItem? parentCat;
    if (cat?.parent != null && cat!.parent!.isNotEmpty) {
      parentCat = store.categoryByPath(cat.parent!);
    } else if (cat == null && catPath.contains(kCategorySep)) {
      final parentName = catPath.split(kCategorySep).first.trim();
      parentCat = store.categoryByPath(parentName);
    }
    return resolve(
      category: cat,
      parentCategory: parentCat,
      rawPath: catPath,
      fallbackType: fallbackType,
      isDark: isDark,
      isTransfer: isTransfer,
    );
  }
}

class CategoryIconBadge extends StatelessWidget {
  final MoneyStore? store;
  final CategoryItem? category;
  final CategoryItem? parentCategory;
  final String? categoryPath;
  final IconData? icon;
  final Color? color;
  final double size;
  final double? iconSize;
  final double? borderRadius;
  final bool isTransfer;
  final String? fallbackType;

  const CategoryIconBadge({
    super.key,
    this.store,
    this.category,
    this.parentCategory,
    this.categoryPath,
    this.icon,
    this.color,
    this.size = 20,
    this.iconSize,
    this.borderRadius,
    this.isTransfer = false,
    this.fallbackType,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final colors = OpenMoneyColors(isDark);

    IconData effectiveIcon;
    Color effectiveColor;

    if (icon != null && color != null) {
      effectiveIcon = icon!;
      effectiveColor = color!;
    } else if (store != null && category == null && categoryPath != null) {
      final resolved = CategoryIconRegistry.resolveForStore(
        store!,
        categoryPath!,
        isDark: isDark,
        fallbackType: fallbackType,
        isTransfer: isTransfer,
      );
      effectiveIcon = icon ?? resolved.icon;
      effectiveColor = color ?? resolved.color;
    } else {
      CategoryItem? resolvedParent = parentCategory;
      if (resolvedParent == null &&
          store != null &&
          category?.parent != null &&
          category!.parent!.isNotEmpty) {
        resolvedParent = store!.categoryByPath(category!.parent!);
      }
      final resolved = CategoryIconRegistry.resolve(
        category: category,
        parentCategory: resolvedParent,
        rawPath: categoryPath,
        fallbackType: fallbackType,
        isDark: isDark,
        isTransfer: isTransfer,
      );
      effectiveIcon = icon ?? resolved.icon;
      effectiveColor = color ?? resolved.color;
    }

    final radius = borderRadius ?? (size * 0.28).clamp(4.0, 10.0);
    final effectiveIconSize = iconSize ?? (size * 0.62).clamp(11.0, 28.0);

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: effectiveColor.withValues(alpha: isDark ? 0.18 : 0.12),
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(
          color: effectiveColor.withValues(alpha: isDark ? 0.28 : 0.20),
          width: 0.75,
        ),
      ),
      alignment: Alignment.center,
      child: Icon(
        effectiveIcon,
        size: effectiveIconSize,
        color: effectiveColor == colors.textMuted ? colors.textSecondary : effectiveColor,
      ),
    );
  }
}
