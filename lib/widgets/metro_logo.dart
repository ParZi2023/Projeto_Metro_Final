import 'package:flutter/material.dart';

/// Widget para exibir o logo do Metrô
/// 
/// [size] - Tamanho do logo (quadrado)
/// [useHorizontalLogo] - Se true, usa metro_logo.png (com texto), se false usa logo_metro_quadrada.png
class MetroLogo extends StatelessWidget {
  final double? size;
  final bool useHorizontalLogo;
  final BoxFit fit;

  const MetroLogo({
    super.key,
    this.size,
    this.useHorizontalLogo = false,
    this.fit = BoxFit.contain,
  });

  @override
  Widget build(BuildContext context) {
    final logoPath = useHorizontalLogo
        ? 'assets/images/logos/metro_logo.png'
        : 'assets/images/logos/logo_metro_quadrada.png';

    Widget logoWidget = Image.asset(
      logoPath,
      fit: fit,
      errorBuilder: (context, error, stackTrace) {
        // Fallback caso a imagem não esteja disponível
        return Container(
          width: size ?? 40,
          height: size ?? 40,
          decoration: BoxDecoration(
            color: Colors.white.withOpacity(0.2),
            shape: BoxShape.circle,
          ),
          child: const Icon(
            Icons.train,
            color: Colors.white,
            size: 24,
          ),
        );
      },
    );

    if (size != null) {
      return SizedBox(
        width: size,
        height: size,
        child: logoWidget,
      );
    }

    return logoWidget;
  }
}

