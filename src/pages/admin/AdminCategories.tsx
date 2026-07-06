import React, { useState, useEffect, useCallback, useMemo } from 'react';
import { Plus, Pencil, Trash2, Search, FolderTree, EyeOff, Eye } from 'lucide-react';
import { Button } from '@/components/ui/button';
import { Input } from '@/components/ui/input';
import { Card } from '@/components/ui/card';
import { Badge } from '@/components/ui/badge';
import { Select, SelectContent, SelectItem, SelectTrigger, SelectValue } from '@/components/ui/select';
import {
  Dialog, DialogContent, DialogHeader, DialogTitle, DialogFooter
} from '@/components/ui/dialog';
import {
  adminFetchAllCategories, adminUpsertCategory, adminDeleteCategory,
  adminToggleCategoryActive, subscribeToTable,
} from '@/services/api';
import { toast } from 'sonner';
import type { Category } from '@/types/types';
import ImageUpload from '@/components/common/ImageUpload';

type CategoryRow = Category & { product_count: number };

const EMPTY: Partial<Category> = {
  name: '', name_az: '', name_ru: '', slug: '', description: '',
  image_url: '', parent_id: null, sort_order: 0, is_active: true,
};

const slugify = (s: string) => s.toLowerCase()
  .replace(/[^a-z0-9əçğıöşü ]/gi, '')
  .replace(/ə/g, 'e').replace(/ç/g, 'c').replace(/ğ/g, 'g')
  .replace(/ı/g, 'i').replace(/ö/g, 'o').replace(/ş/g, 's').replace(/ü/g, 'u')
  .trim().replace(/\s+/g, '-').replace(/-+/g, '-');

const AdminCategories: React.FC = () => {
  const [categories, setCategories] = useState<CategoryRow[]>([]);
  const [loading, setLoading] = useState(true);
  const [search, setSearch] = useState('');
  const [dialog, setDialog] = useState<false | 'create' | 'edit'>(false);
  const [selected, setSelected] = useState<Partial<Category>>(EMPTY);
  const [saving, setSaving] = useState(false);

  const load = useCallback(() => {
    setLoading(true);
    adminFetchAllCategories()
      .then(setCategories)
      .catch(err => toast.error(`Kateqoriyalar yüklənmədi: ${err instanceof Error ? err.message : 'Xəta'}`))
      .finally(() => setLoading(false));
  }, []);

  useEffect(() => { load(); }, [load]);

  // Live sync — reflect changes from other admins/tabs instantly.
  useEffect(() => {
    const unsubscribe = subscribeToTable('categories', () => load());
    return unsubscribe;
  }, [load]);

  const openCreate = () => { setSelected(EMPTY); setDialog('create'); };
  const openEdit = (c: Category) => { setSelected(c); setDialog('edit'); };
  const closeDialog = () => { setDialog(false); setSelected(EMPTY); };

  const setField = (field: string, value: unknown) => setSelected(s => ({ ...s, [field]: value }));

  const handleSave = async () => {
    if (!selected.name?.trim()) { toast.error('Kateqoriya adı vacibdir'); return; }
    if (selected.id && selected.parent_id === selected.id) { toast.error('Kateqoriya öz-özünün alt-kateqoriyası ola bilməz'); return; }
    setSaving(true);
    try {
      const slug = selected.slug?.trim() || slugify(selected.name);
      await adminUpsertCategory({ ...selected, slug });
      toast.success(dialog === 'create' ? 'Kateqoriya yaradıldı!' : 'Kateqoriya yeniləndi!');
      closeDialog();
      load();
    } catch (err) {
      const msg = err instanceof Error ? err.message : 'Naməlum xəta';
      toast.error(`Yadda saxlanmadı: ${msg}`);
    } finally {
      setSaving(false);
    }
  };

  const handleToggleActive = async (c: CategoryRow) => {
    try {
      await adminToggleCategoryActive(c.id, !c.is_active);
      toast.success(c.is_active ? 'Kateqoriya deaktiv edildi' : 'Kateqoriya aktivləşdirildi');
      load();
    } catch (err) {
      toast.error(err instanceof Error ? err.message : 'Xəta baş verdi');
    }
  };

  const handleDelete = async (c: CategoryRow) => {
    if (!confirm(`"${c.name}" kateqoriyasını tamamilə silmək istəyirsiniz?`)) return;
    try {
      await adminDeleteCategory(c.id);
      toast.success('Kateqoriya silindi');
      load();
    } catch (err) {
      toast.error(err instanceof Error ? err.message : 'Silinmə uğursuz oldu');
    }
  };

  const filtered = search
    ? categories.filter(c => c.name.toLowerCase().includes(search.toLowerCase()) || c.slug.toLowerCase().includes(search.toLowerCase()))
    : categories;

  // Parent options for the select — exclude the category being edited (and its own children) to avoid cycles.
  const parentOptions = useMemo(
    () => categories.filter(c => c.id !== selected.id),
    [categories, selected.id]
  );

  const parentName = (id: string | null) => id ? (categories.find(c => c.id === id)?.name ?? '—') : '—';

  return (
    <div className="space-y-4">
      <div className="flex items-center justify-between gap-3 flex-wrap">
        <h1 className="text-xl font-bold text-foreground flex items-center gap-2">
          <FolderTree size={20} className="text-primary" />
          Kateqoriyalar ({categories.length})
        </h1>
        <div className="flex items-center gap-2">
          <div className="relative">
            <Search size={14} className="absolute left-3 top-1/2 -translate-y-1/2 text-muted-foreground" />
            <Input value={search} onChange={e => setSearch(e.target.value)} placeholder="Axtar..." className="pl-9 h-9 bg-muted border-border text-sm w-48" />
          </div>
          <Button size="sm" className="bg-primary text-primary-foreground hover:bg-accent" onClick={openCreate}>
            <Plus size={14} className="mr-1" />Yeni Kateqoriya
          </Button>
        </div>
      </div>

      <Card className="bg-card border-border">
        <div className="overflow-x-auto">
          <table className="w-full whitespace-nowrap">
            <thead>
              <tr className="border-b border-border">
                {['Kateqoriya', 'Slug', 'Üst kateqoriya', 'Məhsul sayı', 'Sıra', 'Status', 'Əməliyyatlar'].map(h => (
                  <th key={h} className="text-left px-4 py-3 text-xs font-semibold text-muted-foreground">{h}</th>
                ))}
              </tr>
            </thead>
            <tbody>
              {loading ? (
                Array.from({ length: 5 }).map((_, i) => (
                  <tr key={i} className="border-b border-border/50">
                    {Array.from({ length: 7 }).map((_, j) => <td key={j} className="px-4 py-3"><div className="h-4 bg-muted rounded animate-pulse" /></td>)}
                  </tr>
                ))
              ) : filtered.length === 0 ? (
                <tr><td colSpan={7} className="px-4 py-10 text-center text-sm text-muted-foreground">
                  Heç bir kateqoriya tapılmadı. "Yeni Kateqoriya" düyməsi ilə əlavə edin.
                </td></tr>
              ) : filtered.map(c => (
                <tr key={c.id} className="border-b border-border/50 hover:bg-muted/20 transition-colors">
                  <td className="px-4 py-3">
                    <div className="flex items-center gap-3">
                      <img src={c.image_url ?? ''} alt={c.name} className="w-9 h-9 rounded object-cover bg-muted shrink-0" />
                      <div>
                        <span className="text-sm font-medium text-foreground block max-w-[220px] truncate">{c.name}</span>
                        {c.name_az && <span className="text-[11px] text-muted-foreground block">{c.name_az}</span>}
                      </div>
                    </div>
                  </td>
                  <td className="px-4 py-3 text-xs text-muted-foreground font-mono">{c.slug}</td>
                  <td className="px-4 py-3 text-xs text-muted-foreground">{parentName(c.parent_id)}</td>
                  <td className="px-4 py-3 text-xs text-muted-foreground">{c.product_count}</td>
                  <td className="px-4 py-3 text-xs text-muted-foreground">{c.sort_order}</td>
                  <td className="px-4 py-3">
                    <Badge className={c.is_active ? 'bg-green-500/10 text-green-400 border border-green-500/20' : 'bg-destructive/10 text-destructive border border-destructive/20'}>
                      {c.is_active ? 'Aktiv' : 'Deaktiv'}
                    </Badge>
                  </td>
                  <td className="px-4 py-3">
                    <div className="flex gap-1">
                      <Button variant="ghost" size="icon" className="h-7 w-7 text-muted-foreground hover:text-primary" onClick={() => openEdit(c)} title="Redaktə et"><Pencil size={13} /></Button>
                      <Button variant="ghost" size="icon" className="h-7 w-7 text-muted-foreground hover:text-yellow-400" onClick={() => handleToggleActive(c)} title={c.is_active ? 'Deaktiv et' : 'Aktivləşdir'}>
                        {c.is_active ? <EyeOff size={13} /> : <Eye size={13} />}
                      </Button>
                      <Button variant="ghost" size="icon" className="h-7 w-7 text-muted-foreground hover:text-destructive" onClick={() => handleDelete(c)} title="Sil"><Trash2 size={13} /></Button>
                    </div>
                  </td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      </Card>

      {/* Create/Edit Dialog */}
      <Dialog open={!!dialog} onOpenChange={v => !v && closeDialog()}>
        <DialogContent className="bg-secondary border-border max-w-[calc(100%-2rem)] md:max-w-xl max-h-[90dvh] overflow-y-auto">
          <DialogHeader>
            <DialogTitle>{dialog === 'create' ? 'Yeni Kateqoriya Əlavə Et' : 'Kateqoriyanı Redaktə Et'}</DialogTitle>
          </DialogHeader>
          <div className="grid grid-cols-1 md:grid-cols-2 gap-4 py-2">
            <div className="md:col-span-2">
              <label className="text-xs text-muted-foreground mb-1 block">Ad (English) *</label>
              <Input value={selected.name ?? ''} onChange={e => setField('name', e.target.value)} placeholder="IP Cameras" className="bg-muted border-border h-9 text-sm" />
            </div>
            <div>
              <label className="text-xs text-muted-foreground mb-1 block">Ad (Azərbaycanca)</label>
              <Input value={selected.name_az ?? ''} onChange={e => setField('name_az', e.target.value)} placeholder="IP Kameralar" className="bg-muted border-border h-9 text-sm" />
            </div>
            <div>
              <label className="text-xs text-muted-foreground mb-1 block">Ad (Русский)</label>
              <Input value={selected.name_ru ?? ''} onChange={e => setField('name_ru', e.target.value)} placeholder="IP камеры" className="bg-muted border-border h-9 text-sm" />
            </div>
            <div>
              <label className="text-xs text-muted-foreground mb-1 block">Slug (URL)</label>
              <Input value={selected.slug ?? ''} onChange={e => setField('slug', e.target.value)} placeholder="avtomatik-yaranacaq" className="bg-muted border-border h-9 text-sm" />
            </div>
            <div>
              <label className="text-xs text-muted-foreground mb-1 block">Sıra nömrəsi</label>
              <Input type="number" value={selected.sort_order ?? 0} onChange={e => setField('sort_order', +e.target.value)} className="bg-muted border-border h-9 text-sm" />
            </div>
            <div className="md:col-span-2">
              <label className="text-xs text-muted-foreground mb-1 block">Üst kateqoriya (alt-kateqoriya üçün)</label>
              <Select value={selected.parent_id ?? 'none'} onValueChange={v => setField('parent_id', v === 'none' ? null : v)}>
                <SelectTrigger className="bg-muted border-border h-9 text-sm"><SelectValue placeholder="Yoxdur (əsas kateqoriya)" /></SelectTrigger>
                <SelectContent className="bg-secondary border-border">
                  <SelectItem value="none">Yoxdur (əsas kateqoriya)</SelectItem>
                  {parentOptions.map(c => <SelectItem key={c.id} value={c.id}>{c.name}</SelectItem>)}
                </SelectContent>
              </Select>
            </div>
            <div className="md:col-span-2">
              <label className="text-xs text-muted-foreground mb-2 block font-semibold">Kateqoriya şəkli</label>
              <ImageUpload bucket="categories" path="categories" currentUrl={selected.image_url ?? ''} onUploaded={url => setField('image_url', url)} label="" aspectRatio="video" />
              <Input value={selected.image_url ?? ''} onChange={e => setField('image_url', e.target.value)} className="bg-muted border-border h-9 text-sm mt-2" placeholder="Və ya şəkil linkini yapışdırın…" />
            </div>
            <div className="md:col-span-2">
              <label className="text-xs text-muted-foreground mb-1 block">Təsvir</label>
              <textarea value={selected.description ?? ''} onChange={e => setField('description', e.target.value)}
                className="w-full bg-muted border border-border rounded px-3 py-2 text-sm text-foreground resize-none h-20 focus:outline-none focus:ring-1 focus:ring-primary" />
            </div>
            <div>
              <label className="flex items-center gap-2 text-sm text-foreground cursor-pointer">
                <input type="checkbox" checked={selected.is_active ?? true} onChange={e => setField('is_active', e.target.checked)} className="accent-primary" />
                Aktiv (saytda görünsün)
              </label>
            </div>
          </div>
          <DialogFooter className="gap-2">
            <Button variant="ghost" className="border border-border" onClick={closeDialog}>Ləğv et</Button>
            <Button className="bg-primary text-primary-foreground hover:bg-accent" onClick={handleSave} disabled={saving}>
              {saving ? 'Yadda saxlanılır...' : 'Yadda saxla'}
            </Button>
          </DialogFooter>
        </DialogContent>
      </Dialog>
    </div>
  );
};

export default AdminCategories;
