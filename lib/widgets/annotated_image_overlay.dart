import 'dart:ui' as ui;
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../utils/app_theme.dart';

/// Widget que desenha sobreposições visuais sobre uma imagem baseado nos dados do Gemini
/// Destaca problemas de segurança, materiais faltantes e discrepâncias
class AnnotatedImageOverlay extends StatefulWidget {
  final String imageUrl;
  final Map<String, dynamic>? geminiData;
  final double width;
  final double height;

  const AnnotatedImageOverlay({
    super.key,
    required this.imageUrl,
    this.geminiData,
    required this.width,
    required this.height,
  });

  @override
  State<AnnotatedImageOverlay> createState() => _AnnotatedImageOverlayState();
}

class _AnnotatedImageOverlayState extends State<AnnotatedImageOverlay> {
  ui.Image? _image;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadImage();
  }

  Future<void> _loadImage() async {
    try {
      final imageProvider = NetworkImage(widget.imageUrl);
      final completer = ImageStreamListener((ImageInfo info, bool _) {
        setState(() {
          _image = info.image;
          _loading = false;
        });
      });
      imageProvider.resolve(const ImageConfiguration()).addListener(completer);
    } catch (e) {
      setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: Stack(
        children: [
          // Imagem de fundo
          Image.network(
            widget.imageUrl,
            width: widget.width,
            height: widget.height,
            fit: BoxFit.contain,
            loadingBuilder: (context, child, loadingProgress) {
              if (loadingProgress == null) {
                _loadImage(); // Carregar imagem para o painter
                return child;
              }
              return Container(
                width: widget.width,
                height: widget.height,
                color: Colors.grey[200],
                child: const Center(child: CircularProgressIndicator()),
              );
            },
            errorBuilder: (context, error, stackTrace) {
              return Container(
                width: widget.width,
                height: widget.height,
                color: Colors.grey[200],
                child: const Center(
                  child: Icon(Icons.error_outline, color: Colors.grey),
                ),
              );
            },
          ),
          // Sobreposição com anotações (se houver dados do Gemini)
          if (widget.geminiData != null && _image != null)
            CustomPaint(
              size: Size(widget.width, widget.height),
              painter: _AnnotationPainter(
                image: _image!,
                geminiData: widget.geminiData!,
                imageUrl: widget.imageUrl,
              ),
            ),
        ],
      ),
    );
  }
}

class _AnnotationPainter extends CustomPainter {
  final ui.Image image;
  final Map<String, dynamic> geminiData;
  final String imageUrl;

  _AnnotationPainter({
    required this.image,
    required this.geminiData,
    required this.imageUrl,
  });

  @override
  void paint(Canvas canvas, Size size) {
    // Não desenhar a imagem aqui, ela já está no Stack
    // Apenas desenhar as sobreposições visuais dos elementos faltantes

    // Extrair dados do Gemini
    final missingMaterials = geminiData['missingMaterials'] as List<dynamic>? ?? [];

    if (missingMaterials.isEmpty) return;

    // Calcular a área efetiva onde a imagem está sendo exibida
    // Considerando BoxFit.contain que mantém o aspect ratio
    // Proteção contra divisão por zero
    if (image.width <= 0 || image.height <= 0 || size.width <= 0 || size.height <= 0) {
      return; // Não desenhar se dimensões inválidas
    }
    
    final imageAspectRatio = image.width / image.height;
    final widgetAspectRatio = size.width / size.height;
    
    // Calcular dimensões efetivas da imagem dentro do widget
    double effectiveWidth, effectiveHeight, offsetX, offsetY;
    
    if (imageAspectRatio > widgetAspectRatio) {
      // Imagem é mais larga - altura se ajusta
      effectiveWidth = size.width;
      effectiveHeight = size.width / imageAspectRatio;
      offsetX = 0;
      offsetY = (size.height - effectiveHeight) / 2;
    } else {
      // Imagem é mais alta - largura se ajusta
      effectiveWidth = size.height * imageAspectRatio;
      effectiveHeight = size.height;
      offsetX = (size.width - effectiveWidth) / 2;
      offsetY = 0;
    }

    // Desenhar sobreposições dos elementos faltantes com círculos/setas simples
    // LIMITAR a 6 elementos mais importantes para evitar sobrecarga visual
    final maxElements = 6;
    final materialsToShow = missingMaterials.length > maxElements 
        ? missingMaterials.sublist(0, maxElements)
        : missingMaterials;
    
    for (int i = 0; i < materialsToShow.length; i++) {
      final material = materialsToShow[i];
      final element = material['element'] as String? ?? 'Elemento';
      final type = material['type'] as String? ?? 'structural';
      final position = material['position'] as Map<String, dynamic>?;
      
      if (position != null) {
        // Desenhar elemento faltante com círculo/seta simples
        _drawSimpleMarker(
          canvas: canvas,
          size: size,
          element: element,
          type: type,
          position: position,
          index: i + 1, // Número do marcador (1, 2, 3...)
          effectiveWidth: effectiveWidth,
          effectiveHeight: effectiveHeight,
          offsetX: offsetX,
          offsetY: offsetY,
        );
      }
    }
  }

  // Desenhar marcador simples (círculo + seta) para elementos faltantes
  void _drawSimpleMarker({
    required Canvas canvas,
    required Size size,
    required String element,
    required String type,
    required Map<String, dynamic> position,
    required int index,
    required double effectiveWidth,
    required double effectiveHeight,
    required double offsetX,
    required double offsetY,
  }) {
    // Converter porcentagens para coordenadas reais
    final centerX = (position['x'] as num? ?? 0).toDouble() / 100 * effectiveWidth + offsetX;
    final centerY = (position['y'] as num? ?? 0).toDouble() / 100 * effectiveHeight + offsetY;
    final width = (position['width'] as num? ?? 20).toDouble() / 100 * effectiveWidth;
    final height = (position['height'] as num? ?? 20).toDouble() / 100 * effectiveHeight;

    // Detectar tipo para cor
    final detectedType = _detectElementType(element, type);
    final color = _getElementColor(detectedType);
    
    // Tamanho do círculo baseado no tamanho do elemento
    final circleRadius = math.max(12.0, math.min(width, height) * 0.3).clamp(12.0, 20.0);
    
    // Desenhar círculo com borda
    final circlePaint = Paint()
      ..color = color.withOpacity(0.3)
      ..style = PaintingStyle.fill;
    canvas.drawCircle(Offset(centerX, centerY), circleRadius, circlePaint);
    
    final borderPaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3;
    canvas.drawCircle(Offset(centerX, centerY), circleRadius, borderPaint);
    
    // Desenhar número no centro do círculo
    final textPainter = TextPainter(
      text: TextSpan(
        text: index.toString(),
        style: TextStyle(
          color: Colors.white,
          fontSize: 12,
          fontWeight: FontWeight.bold,
        ),
      ),
      textDirection: TextDirection.ltr,
      textAlign: TextAlign.center,
    );
    textPainter.layout();
    textPainter.paint(
      canvas,
      Offset(centerX - textPainter.width / 2, centerY - textPainter.height / 2),
    );
    
    // Desenhar seta apontando para o elemento (do canto mais próximo para o centro)
    final arrowLength = circleRadius + 8;
    final arrowStartX = centerX - arrowLength;
    final arrowStartY = centerY - arrowLength;
    
    // Ajustar posição da seta para não sair da imagem
    double finalArrowStartX = arrowStartX;
    double finalArrowStartY = arrowStartY;
    
    if (arrowStartX < 0) finalArrowStartX = centerX + arrowLength;
    if (arrowStartY < 0) finalArrowStartY = centerY + arrowLength;
    if (arrowStartX > size.width) finalArrowStartX = centerX - arrowLength;
    if (arrowStartY > size.height) finalArrowStartY = centerY - arrowLength;
    
    // Desenhar linha da seta
    final arrowPaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    
    canvas.drawLine(
      Offset(finalArrowStartX, finalArrowStartY),
      Offset(centerX - circleRadius * 0.7, centerY - circleRadius * 0.7),
      arrowPaint,
    );
    
    // Desenhar ponta da seta (pequeno triângulo)
    final arrowPath = Path();
    final arrowTipX = centerX - circleRadius * 0.7;
    final arrowTipY = centerY - circleRadius * 0.7;
    final arrowSize = 6.0;
    
    // Calcular direção da seta
    final dx = arrowTipX - finalArrowStartX;
    final dy = arrowTipY - finalArrowStartY;
    final angle = math.atan2(dy, dx);
    
    // Ponta da seta (triângulo)
    arrowPath.moveTo(arrowTipX, arrowTipY);
    arrowPath.lineTo(
      arrowTipX - arrowSize * math.cos(angle - math.pi / 6),
      arrowTipY - arrowSize * math.sin(angle - math.pi / 6),
    );
    arrowPath.lineTo(
      arrowTipX - arrowSize * math.cos(angle + math.pi / 6),
      arrowTipY - arrowSize * math.sin(angle + math.pi / 6),
    );
    arrowPath.close();
    
    final arrowFillPaint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;
    canvas.drawPath(arrowPath, arrowFillPaint);
  }

  // Detectar tipo de elemento baseado no nome e tipo fornecido
  String _detectElementType(String element, String type) {
    final elementLower = element.toLowerCase();
    
    // Detectar guarda-corpos/railings
    if (elementLower.contains('guarda') || 
        elementLower.contains('corpo') || 
        elementLower.contains('corrimão') ||
        elementLower.contains('railing') ||
        elementLower.contains('balustrade')) {
      return 'railing';
    }
    
    // Detectar outros elementos comuns
    if (elementLower.contains('telhado') || elementLower.contains('cobertura') || elementLower.contains('roof')) {
      return 'roof';
    }
    if (elementLower.contains('pilar') || elementLower.contains('coluna') || elementLower.contains('column')) {
      return 'column';
    }
    if (elementLower.contains('viga') || elementLower.contains('beam')) {
      return 'beam';
    }
    if (elementLower.contains('porta') || elementLower.contains('door')) {
      return 'door';
    }
    if (elementLower.contains('janela') || elementLower.contains('window')) {
      return 'window';
    }
    if (elementLower.contains('parede') || elementLower.contains('wall')) {
      return 'wall';
    }
    
    // Se o tipo fornecido for válido, usar ele
    if (type.isNotEmpty && type != 'structural' && type != 'finishing' && type != 'installation') {
      return type;
    }
    
    // Fallback baseado no tipo genérico
    if (type == 'finishing') {
      return 'finishing';
    }
    if (type == 'installation') {
      return 'installation';
    }
    
    return 'structural';
  }

  void _drawRoof(Canvas canvas, Size size, double x, double y, double width, double height, Color color, String label) {
    // Desenhar telhado como triângulo/polígono
    final path = Path();
    path.moveTo(x, y + height);
    path.lineTo(x + width / 2, y);
    path.lineTo(x + width, y + height);
    path.close();
    
    final paint = Paint()
      ..color = color.withOpacity(0.4)
      ..style = PaintingStyle.fill;
    canvas.drawPath(path, paint);
    
    final borderPaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3;
    canvas.drawPath(path, borderPaint);
    
    // Padrão de telhas (linhas diagonais)
    final patternPaint = Paint()
      ..color = color.withOpacity(0.6)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    for (int i = 0; i < 5; i++) {
      final offset = (width / 5) * i;
      canvas.drawLine(
        Offset(x + offset, y + height),
        Offset(x + width / 2, y + (height / 5) * i),
        patternPaint,
      );
    }
    
    // Label
    _drawLabel(canvas, size, x + width / 2, y - 20, label, color);
  }

  void _drawWall(Canvas canvas, Size size, double x, double y, double width, double height, Color color, String label) {
    // Desenhar parede como retângulo
    final rect = RRect.fromRectAndRadius(
      Rect.fromLTWH(x, y, width, height),
      const Radius.circular(4),
    );
    
    final paint = Paint()
      ..color = color.withOpacity(0.35)
      ..style = PaintingStyle.fill;
    canvas.drawRRect(rect, paint);
    
    final borderPaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3;
    canvas.drawRRect(rect, borderPaint);
    
    // Padrão de tijolos (linhas horizontais)
    final patternPaint = Paint()
      ..color = color.withOpacity(0.5)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    for (int i = 1; i < 4; i++) {
      final lineY = y + (height / 4) * i;
      canvas.drawLine(
        Offset(x, lineY),
        Offset(x + width, lineY),
        patternPaint,
      );
    }
    
    // Label fora da área sobreposta
    _drawLabel(canvas, size, x + width / 2, y - 20, label, color);
  }

  void _drawColumn(Canvas canvas, Size size, double x, double y, double width, double height, Color color, String label) {
    // Desenhar pilar como retângulo vertical
    final rect = RRect.fromRectAndRadius(
      Rect.fromLTWH(x, y, width, height),
      const Radius.circular(8),
    );
    
    final paint = Paint()
      ..color = color.withOpacity(0.4)
      ..style = PaintingStyle.fill;
    canvas.drawRRect(rect, paint);
    
    final borderPaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3;
    canvas.drawRRect(rect, borderPaint);
    
    // Label fora da área sobreposta
    _drawLabel(canvas, size, x + width / 2, y - 20, label, color);
  }

  void _drawBeam(Canvas canvas, Size size, double x, double y, double width, double height, Color color, String label) {
    // Desenhar viga como retângulo horizontal
    final rect = RRect.fromRectAndRadius(
      Rect.fromLTWH(x, y, width, height),
      const Radius.circular(4),
    );
    
    final paint = Paint()
      ..color = color.withOpacity(0.4)
      ..style = PaintingStyle.fill;
    canvas.drawRRect(rect, paint);
    
    final borderPaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3;
    canvas.drawRRect(rect, borderPaint);
    
    // Label fora da área sobreposta
    _drawLabel(canvas, size, x + width / 2, y - 20, label, color);
  }

  void _drawDoor(Canvas canvas, Size size, double x, double y, double width, double height, Color color, String label) {
    // Desenhar porta como retângulo com arco no topo
    final rect = RRect.fromRectAndRadius(
      Rect.fromLTWH(x, y, width, height),
      const Radius.circular(8),
    );
    
    final paint = Paint()
      ..color = color.withOpacity(0.4)
      ..style = PaintingStyle.fill;
    canvas.drawRRect(rect, paint);
    
    final borderPaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3;
    canvas.drawRRect(rect, borderPaint);
    
    // Maçaneta
    final handlePaint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;
    canvas.drawCircle(Offset(x + width - 10, y + height / 2), 4, handlePaint);
    
    // Label fora da área sobreposta
    _drawLabel(canvas, size, x + width / 2, y - 20, label, color);
  }

  void _drawWindow(Canvas canvas, Size size, double x, double y, double width, double height, Color color, String label) {
    // Desenhar janela como retângulo com divisões
    final rect = RRect.fromRectAndRadius(
      Rect.fromLTWH(x, y, width, height),
      const Radius.circular(6),
    );
    
    final paint = Paint()
      ..color = color.withOpacity(0.3)
      ..style = PaintingStyle.fill;
    canvas.drawRRect(rect, paint);
    
    final borderPaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3;
    canvas.drawRRect(rect, borderPaint);
    
    // Divisões (cruzeta)
    final divisionPaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    canvas.drawLine(
      Offset(x + width / 2, y),
      Offset(x + width / 2, y + height),
      divisionPaint,
    );
    canvas.drawLine(
      Offset(x, y + height / 2),
      Offset(x + width, y + height / 2),
      divisionPaint,
    );
    
    // Label
    _drawLabel(canvas, size, x + width / 2, y - 15, label, color);
  }

  void _drawRailing(Canvas canvas, Size size, double x, double y, double width, double height, Color color, String label) {
    // Desenhar guarda-corpo como linha seguindo a forma
    // Se altura for pequena, é horizontal (patamar)
    // Se altura for maior que largura, é vertical ou inclinado (escada)
    
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round;
    
    final fillPaint = Paint()
      ..color = color.withOpacity(0.3)
      ..style = PaintingStyle.fill;
    
    // Determinar se é horizontal ou inclinado
    final isHorizontal = height < width * 0.3;
    final isVertical = width < height * 0.3;
    
    if (isHorizontal) {
      // Guarda-corpo horizontal (patamar)
      final lineY = y + height / 2;
      final linePath = Path()
        ..moveTo(x, lineY)
        ..lineTo(x + width, lineY);
      
      // Desenhar área de influência (faixa horizontal)
      final areaRect = RRect.fromRectAndRadius(
        Rect.fromLTWH(x, y, width, height),
        const Radius.circular(2),
      );
      canvas.drawRRect(areaRect, fillPaint);
      
      // Linha principal
      canvas.drawPath(linePath, paint);
      
      // Pequenos traços verticais para indicar suportes
      final supportPaint = Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2;
      for (int i = 0; i <= 4; i++) {
        final offsetX = x + (width / 4) * i;
        canvas.drawLine(
          Offset(offsetX, lineY - 8),
          Offset(offsetX, lineY + 8),
          supportPaint,
        );
      }
      
      // Label acima da linha
      _drawLabel(canvas, size, x + width / 2, y - 20, label, color);
    } else if (isVertical) {
      // Guarda-corpo vertical
      final lineX = x + width / 2;
      final linePath = Path()
        ..moveTo(lineX, y)
        ..lineTo(lineX, y + height);
      
      // Desenhar área de influência
      final areaRect = RRect.fromRectAndRadius(
        Rect.fromLTWH(x, y, width, height),
        const Radius.circular(2),
      );
      canvas.drawRRect(areaRect, fillPaint);
      
      // Linha principal
      canvas.drawPath(linePath, paint);
      
      // Label ao lado
      _drawLabel(canvas, size, x + width + 10, y + height / 2, label, color);
    } else {
      // Guarda-corpo inclinado (escada) - desenhar como linha diagonal
      final linePath = Path()
        ..moveTo(x, y + height)
        ..lineTo(x + width, y);
      
      // Desenhar área de influência (faixa ao longo da linha)
      final areaPath = Path();
      final perpendicular = 8.0; // Largura da faixa
      areaPath.moveTo(x - perpendicular, y + height);
      areaPath.lineTo(x + width - perpendicular, y);
      areaPath.lineTo(x + width + perpendicular, y);
      areaPath.lineTo(x + perpendicular, y + height);
      areaPath.close();
      canvas.drawPath(areaPath, fillPaint);
      
      // Linha principal
      canvas.drawPath(linePath, paint);
      
      // Pequenos traços perpendiculares para indicar suportes
      final supportPaint = Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2;
      for (int i = 0; i <= 4; i++) {
        final t = i / 4.0;
        final pointX = x + width * t;
        final pointY = y + height * (1 - t);
        final angle = math.atan2(height, width);
        final perpX = pointX + math.cos(angle + math.pi / 2) * 8;
        final perpY = pointY + math.sin(angle + math.pi / 2) * 8;
        final perpX2 = pointX + math.cos(angle - math.pi / 2) * 8;
        final perpY2 = pointY + math.sin(angle - math.pi / 2) * 8;
        canvas.drawLine(
          Offset(perpX, perpY),
          Offset(perpX2, perpY2),
          supportPaint,
        );
      }
      
      // Label acima da linha
      _drawLabel(canvas, size, x + width / 2, y - 20, label, color);
    }
  }

  void _drawGenericElement(Canvas canvas, Size size, double x, double y, double width, double height, Color color, String label) {
    // Desenhar elemento genérico como retângulo
    final rect = RRect.fromRectAndRadius(
      Rect.fromLTWH(x, y, width, height),
      const Radius.circular(8),
    );
    
    final paint = Paint()
      ..color = color.withOpacity(0.4)
      ..style = PaintingStyle.fill;
    canvas.drawRRect(rect, paint);
    
    final borderPaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3;
    canvas.drawRRect(rect, borderPaint);
    
    // Padrão diagonal
    final patternPaint = Paint()
      ..color = color.withOpacity(0.5)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    canvas.drawLine(
      Offset(x, y),
      Offset(x + width, y + height),
      patternPaint,
    );
    canvas.drawLine(
      Offset(x + width, y),
      Offset(x, y + height),
      patternPaint,
    );
    
    // Label fora da área sobreposta
    _drawLabel(canvas, size, x + width / 2, y - 20, label, color);
  }

  void _drawLabel(Canvas canvas, Size size, double x, double y, String label, Color color) {
    // Truncar label se muito longo (máximo 40 caracteres)
    final displayLabel = label.length > 40 
        ? '${label.substring(0, 37)}...' 
        : label;
    
    final textPainter = TextPainter(
      text: TextSpan(
        text: displayLabel,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 11,
          fontWeight: FontWeight.bold,
        ),
      ),
      textDirection: TextDirection.ltr,
      textAlign: TextAlign.center,
      maxLines: 2, // Permitir até 2 linhas
    );
    
    // Limitar largura máxima do texto (80% da largura do canvas)
    final maxWidth = size.width * 0.8;
    textPainter.layout(maxWidth: maxWidth);
    
    // Verificar se o label cabe na posição desejada
    // Se estiver muito próximo das bordas, ajustar posição
    final padding = 6.0;
    final labelWidth = textPainter.width + padding * 2;
    final labelHeight = textPainter.height + padding * 2;
    
    // Ajustar posição X se necessário para não cortar nas bordas
    double adjustedX = x;
    if (x - labelWidth / 2 < 0) {
      adjustedX = labelWidth / 2 + padding;
    } else if (x + labelWidth / 2 > size.width) {
      adjustedX = size.width - labelWidth / 2 - padding;
    }
    
    // Ajustar posição Y se necessário (evitar cortar no topo ou base)
    double adjustedY = y;
    if (y - labelHeight < 0) {
      adjustedY = labelHeight + padding;
    } else if (y + labelHeight > size.height) {
      adjustedY = size.height - labelHeight - padding;
    }
    
    // Desenhar fundo semi-transparente para melhor legibilidade
    final bgRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(
        adjustedX - textPainter.width / 2 - padding,
        adjustedY - padding,
        textPainter.width + padding * 2,
        textPainter.height + padding * 2,
      ),
      const Radius.circular(4),
    );
    
    final bgPaint = Paint()
      ..color = Colors.black.withOpacity(0.85) // Mais opaco para melhor legibilidade
      ..style = PaintingStyle.fill;
    canvas.drawRRect(bgRect, bgPaint);
    
    // Borda colorida
    final borderPaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    canvas.drawRRect(bgRect, borderPaint);
    
    // Desenhar texto
    textPainter.paint(
      canvas,
      Offset(adjustedX - textPainter.width / 2, adjustedY),
    );
  }

  Color _getElementColor(String type) {
    switch (type) {
      case 'roof':
        return Colors.blue.shade400; // Azul para telhado
      case 'wall':
        return Colors.orange.shade400; // Laranja para parede
      case 'column':
        return Colors.red.shade400; // Vermelho para pilar
      case 'beam':
        return Colors.purple.shade400; // Roxo para viga
      case 'door':
        return Colors.green.shade400; // Verde para porta
      case 'window':
        return Colors.cyan.shade400; // Ciano para janela
      case 'finishing':
        return Colors.amber.shade400; // Amarelo para acabamento
      case 'installation':
        return Colors.teal.shade400; // Verde-azulado para instalação
      case 'railing':
        return Colors.amber.shade600; // Amarelo mais escuro para guarda-corpos
      default:
        return Colors.grey.shade400; // Cinza para genérico
    }
  }


  Color _getSeverityColor(String severity) {
    switch (severity) {
      case 'critical':
        return Colors.red.shade700;
      case 'high':
        return Colors.orange.shade600;
      case 'medium':
        return Colors.amber.shade600;
      case 'low':
        return Colors.blue.shade600;
      default:
        return Colors.grey.shade600;
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

