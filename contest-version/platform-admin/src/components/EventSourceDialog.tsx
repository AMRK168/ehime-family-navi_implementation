import { useState, useEffect } from 'react';
import {
  Dialog, DialogTitle, DialogContent, DialogActions,
  Button, TextField, MenuItem, Select, FormControl, InputLabel,
  Box, CircularProgress,
} from '@mui/material';
import { getAllTenantIds, getTenantLabel } from '../data/tenantLabels';
import type { EventSource, EventSourceFormData } from '../types/eventSource';

interface EventSourceDialogProps {
  open: boolean;
  source: EventSource | null;
  onClose: () => void;
  onSubmit: (data: EventSourceFormData) => Promise<void>;
}

const URL_PATTERN = /^https?:\/\/.+/;

export default function EventSourceDialog({ open, source, onClose, onSubmit }: EventSourceDialogProps) {
  const [tenantId, setTenantId] = useState('');
  const [name, setName] = useState('');
  const [url, setUrl] = useState('');
  const [sourceType, setSourceType] = useState<'html_link_list' | 'html_scrape'>('html_link_list');
  const [errors, setErrors] = useState<{ tenant_id?: string; name?: string; url?: string }>({});
  const [submitting, setSubmitting] = useState(false);

  useEffect(() => {
    if (open) {
      if (source) {
        setTenantId(source.tenant_id);
        setName(source.name);
        setUrl(source.url);
        setSourceType(source.source_type);
      } else {
        setTenantId('');
        setName('');
        setUrl('');
        setSourceType('html_link_list');
      }
      setErrors({});
      setSubmitting(false);
    }
  }, [open, source]);

  function validate(): boolean {
    const newErrors: { tenant_id?: string; name?: string; url?: string } = {};

    if (!tenantId) {
      newErrors.tenant_id = 'テナントを選択してください';
    }

    const trimmedName = name.trim();
    if (!trimmedName) {
      newErrors.name = '名前を入力してください';
    } else if (trimmedName.length > 200) {
      newErrors.name = '名前は200文字以内で入力してください';
    }

    if (!url.trim()) {
      newErrors.url = 'URLを入力してください';
    } else if (!URL_PATTERN.test(url.trim())) {
      newErrors.url = '有効なHTTPまたはHTTPS URLを入力してください';
    }

    setErrors(newErrors);
    return Object.keys(newErrors).length === 0;
  }

  async function handleSubmit() {
    if (!validate()) return;

    setSubmitting(true);
    try {
      await onSubmit({
        tenant_id: tenantId,
        name: name.trim(),
        url: url.trim(),
        source_type: sourceType,
      });
    } catch {
      // Error handled by parent
    } finally {
      setSubmitting(false);
    }
  }

  return (
    <Dialog open={open} onClose={onClose} maxWidth="sm" fullWidth>
      <DialogTitle>{source ? 'ソース編集' : 'ソース追加'}</DialogTitle>
      <DialogContent>
        <Box sx={{ display: 'flex', flexDirection: 'column', gap: 2, mt: 1 }}>
          <FormControl fullWidth required error={!!errors.tenant_id}>
            <InputLabel>テナント</InputLabel>
            <Select
              value={tenantId}
              label="テナント"
              onChange={(e) => setTenantId(e.target.value)}
            >
              {getAllTenantIds().map((id) => (
                <MenuItem key={id} value={id}>
                  {getTenantLabel(id)}
                </MenuItem>
              ))}
            </Select>
            {errors.tenant_id && (
              <Box sx={{ color: 'error.main', fontSize: '0.75rem', mt: 0.5, ml: 1.75 }}>
                {errors.tenant_id}
              </Box>
            )}
          </FormControl>
          <TextField
            label="名前"
            value={name}
            onChange={(e) => setName(e.target.value)}
            error={!!errors.name}
            helperText={errors.name}
            required
            fullWidth
          />
          <TextField
            label="URL"
            value={url}
            onChange={(e) => setUrl(e.target.value)}
            error={!!errors.url}
            helperText={errors.url}
            required
            fullWidth
            placeholder="https://example.com/events"
          />
          <FormControl fullWidth>
            <InputLabel>種別</InputLabel>
            <Select
              value={sourceType}
              label="種別"
              onChange={(e) => setSourceType(e.target.value as 'html_link_list' | 'html_scrape')}
            >
              <MenuItem value="html_link_list">リンク一覧ページ</MenuItem>
              <MenuItem value="html_scrape">HTMLスクレイプ</MenuItem>
            </Select>
          </FormControl>
        </Box>
      </DialogContent>
      <DialogActions>
        <Button onClick={onClose} disabled={submitting}>キャンセル</Button>
        <Button
          onClick={handleSubmit}
          variant="contained"
          disabled={submitting}
          startIcon={submitting ? <CircularProgress size={16} /> : undefined}
        >
          {source ? '更新' : '追加'}
        </Button>
      </DialogActions>
    </Dialog>
  );
}
