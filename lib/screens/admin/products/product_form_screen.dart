import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/validators.dart';
import '../../../data/models/models.dart';
import '../../../data/services/catalog_service.dart';
import '../../../widgets/app_image.dart';
import '../../../widgets/common.dart';
import '../../../widgets/image_picker_field.dart';

/// [ADMIN] Form thêm / sửa sản phẩm.
/// Thêm: bắt buộc có ảnh. Sửa: nếu chọn ảnh mới thì server lưu ảnh mới và xóa ảnh cũ.
class ProductFormScreen extends StatefulWidget {
  final Product? product;
  final int? defaultCategoryId;
  const ProductFormScreen({super.key, this.product, this.defaultCategoryId});

  @override
  State<ProductFormScreen> createState() => _ProductFormScreenState();
}

class _ProductFormScreenState extends State<ProductFormScreen> {
  final _form = GlobalKey<FormState>();
  final _service = CatalogService();
  late final _name = TextEditingController(text: widget.product?.name);
  late final _desc = TextEditingController(text: widget.product?.description);
  late final _price = TextEditingController(text: widget.product?.price.toStringAsFixed(0));
  late final _stock = TextEditingController(text: widget.product?.stock.toString() ?? '10');
  late final _unit = TextEditingController(text: widget.product?.unit ?? 'cái');
  late final Future<List<Category>> _categories = _service.categories();
  late int? _categoryId = widget.product?.categoryId ?? widget.defaultCategoryId;
  XFile? _image;
  // Quay về ảnh trước lần đổi gần nhất (chưa lưu)
  bool _restore = false;
  bool _saving = false;

  bool get _isEdit => widget.product != null;

  @override
  void dispose() {
    for (final c in [_name, _desc, _price, _stock, _unit]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    if (!_isEdit && _image == null) {
      showSnack(context, 'Vui lòng chọn hình ảnh sản phẩm', error: true);
      return;
    }
    setState(() => _saving = true);
    final price = Validators.parseNumber(_price.text);
    final stock = int.parse(_stock.text.trim());
    final ok = await runAction(context, () async {
      if (_isEdit) {
        await _service.updateProduct(
          widget.product!.id,
          name: _name.text.trim(),
          description: _desc.text.trim(),
          price: price,
          stock: stock,
          unit: _unit.text.trim(),
          categoryId: _categoryId!,
          image: _image,
          restorePreviousImage: _restore && _image == null,
        );
      } else {
        await _service.createProduct(
          name: _name.text.trim(),
          description: _desc.text.trim(),
          price: price,
          stock: stock,
          unit: _unit.text.trim(),
          categoryId: _categoryId!,
          image: _image!,
        );
      }
    }, success: _isEdit ? 'Đã cập nhật sản phẩm' : 'Đã thêm sản phẩm');
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) Navigator.pop(context, true);
  }

  /// Ảnh trước lần đổi gần nhất: bấm để dùng lại (hoặc giữ ảnh hiện tại nếu đổi ý).
  Widget _previousImage() {
    final other = _restore ? widget.product!.imageUrl : widget.product!.previousImageUrl;
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(color: AppColors.primarySoft, borderRadius: BorderRadius.circular(12)),
      child: Row(
        children: [
          AppImage(url: other, width: 56, height: 56, radius: BorderRadius.circular(8)),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              _restore ? 'Sẽ quay về ảnh cũ khi bấm Lưu.' : 'Ảnh trước khi đổi vẫn được giữ lại.',
              style: TextStyle(color: AppColors.textSecondary, fontSize: 13),
            ),
          ),
          TextButton.icon(
            onPressed: () => setState(() => _restore = !_restore),
            icon: Icon(_restore ? Icons.redo_rounded : Icons.undo_rounded),
            label: Text(_restore ? 'Giữ ảnh hiện tại' : 'Dùng lại ảnh cũ'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final fields = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextFormField(
          controller: _name,
          validator: (v) => Validators.required(v, 'tên sản phẩm'),
          decoration: const InputDecoration(labelText: 'Tên sản phẩm *', prefixIcon: Icon(Icons.shopping_bag_outlined)),
        ),
        const SizedBox(height: 14),
        FutureBuilder<List<Category>>(
          future: _categories,
          builder: (context, snap) => DropdownButtonFormField<int>(
            initialValue: _categoryId,
            isExpanded: true,
            validator: (v) => v == null ? 'Vui lòng chọn danh mục' : null,
            decoration: const InputDecoration(labelText: 'Danh mục *', prefixIcon: Icon(Icons.category_outlined)),
            items: [for (final c in snap.data ?? <Category>[]) DropdownMenuItem(value: c.id, child: Text(c.name))],
            onChanged: (v) => setState(() => _categoryId = v),
          ),
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              flex: 3,
              child: TextFormField(
                controller: _price,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                validator: (v) => Validators.positiveNumber(v, 'Giá'),
                decoration: const InputDecoration(labelText: 'Giá (đ) *', prefixIcon: Icon(Icons.sell_outlined)),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              flex: 2,
              child: TextFormField(
                controller: _unit,
                validator: (v) => Validators.required(v, 'đơn vị'),
                decoration: const InputDecoration(labelText: 'Đơn vị *'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        TextFormField(
          controller: _stock,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          validator: (v) => (v == null || v.isEmpty) ? 'Vui lòng nhập tồn kho' : null,
          decoration: const InputDecoration(labelText: 'Tồn kho *', prefixIcon: Icon(Icons.warehouse_outlined)),
        ),
        const SizedBox(height: 14),
        TextFormField(
          controller: _desc,
          maxLines: 4,
          decoration: const InputDecoration(labelText: 'Mô tả', alignLabelWithHint: true),
        ),
      ],
    );

    final image = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(_isEdit ? 'Hình ảnh (chọn ảnh mới để thay)' : 'Hình ảnh sản phẩm *', style: const TextStyle(fontWeight: FontWeight.w700)),
        const SizedBox(height: 10),
        ImagePickerField(
          key: ValueKey(_restore),
          currentUrl: _restore ? widget.product?.previousImageUrl : widget.product?.imageUrl,
          height: 260,
          onPicked: (f) => setState(() {
            _image = f;
            if (f != null) _restore = false;
          }),
        ),
        if (_isEdit && widget.product!.previousImageUrl != null && _image == null) _previousImage(),
      ],
    );

    return Scaffold(
      appBar: AppBar(actions: const [HomeButton()], title: Text(_isEdit ? 'Sửa sản phẩm' : 'Thêm sản phẩm')),
      body: Form(
        key: _form,
        child: ResponsiveCenter(
          maxWidth: 980,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: isWide(context)
                      ? Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(flex: 2, child: image),
                            const SizedBox(width: 20),
                            Expanded(flex: 3, child: fields),
                          ],
                        )
                      : Column(children: [image, const SizedBox(height: 16), fields]),
                ),
              ),
              const SizedBox(height: 18),
              PrimaryButton(
                label: _isEdit ? 'Lưu thay đổi' : 'Thêm sản phẩm',
                icon: Icons.save_rounded,
                loading: _saving,
                onPressed: _save,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
