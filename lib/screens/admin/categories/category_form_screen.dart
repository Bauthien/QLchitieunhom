import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/utils/validators.dart';
import '../../../data/models/models.dart';
import '../../../data/services/catalog_service.dart';
import '../../../widgets/common.dart';
import '../../../widgets/image_picker_field.dart';

/// [ADMIN] Form thêm / sửa danh mục (có upload ảnh; sửa ảnh mới thì server xóa ảnh cũ).
class CategoryFormScreen extends StatefulWidget {
  final Category? category; // null = thêm mới
  const CategoryFormScreen({super.key, this.category});

  @override
  State<CategoryFormScreen> createState() => _CategoryFormScreenState();
}

class _CategoryFormScreenState extends State<CategoryFormScreen> {
  final _form = GlobalKey<FormState>();
  final _service = CatalogService();
  late final _name = TextEditingController(text: widget.category?.name);
  late final _desc = TextEditingController(text: widget.category?.description);
  XFile? _image;
  bool _removeImage = false;
  bool _saving = false;

  bool get _isEdit => widget.category != null;

  @override
  void dispose() {
    _name.dispose();
    _desc.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _saving = true);
    final ok = await runAction(context, () async {
      if (_isEdit) {
        await _service.updateCategory(
          widget.category!.id,
          name: _name.text.trim(),
          description: _desc.text.trim(),
          image: _image,
          removeImage: _removeImage && _image == null,
        );
      } else {
        await _service.createCategory(name: _name.text.trim(), description: _desc.text.trim(), image: _image);
      }
    }, success: _isEdit ? 'Đã cập nhật danh mục' : 'Đã thêm danh mục');
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(actions: const [HomeButton()], title: Text(_isEdit ? 'Sửa danh mục' : 'Thêm danh mục')),
      body: ResponsiveCenter(
        maxWidth: 640,
        child: Form(
          key: _form,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text('Hình ảnh danh mục', style: TextStyle(fontWeight: FontWeight.w700)),
                      const SizedBox(height: 10),
                      ImagePickerField(
                        currentUrl: widget.category?.imageUrl,
                        onPicked: (f) => _image = f,
                        onRemoveCurrent: () => _removeImage = true,
                      ),
                      const SizedBox(height: 16),
                      TextFormField(
                        controller: _name,
                        validator: (v) => Validators.required(v, 'tên danh mục'),
                        decoration: const InputDecoration(labelText: 'Tên danh mục *', prefixIcon: Icon(Icons.label_outline_rounded)),
                      ),
                      const SizedBox(height: 14),
                      TextFormField(
                        controller: _desc,
                        maxLines: 3,
                        decoration: const InputDecoration(labelText: 'Mô tả', alignLabelWithHint: true),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 18),
              PrimaryButton(
                label: _isEdit ? 'Lưu thay đổi' : 'Thêm danh mục',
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
