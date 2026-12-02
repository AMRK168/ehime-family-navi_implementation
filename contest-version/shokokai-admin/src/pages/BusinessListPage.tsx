import { useState, useEffect } from 'react';
import {
  Box, Typography, Chip, TextField, MenuItem, Select, FormControl,
  InputLabel, Table, TableBody, TableCell, TableContainer, TableHead,
  TableRow, Paper, IconButton, Button, Snackbar, Alert,
} from '@mui/material';
import { Edit, Block, CheckCircle } from '@mui/icons-material';
import { getBusinesses, updateBusinessStatus } from '../store/localStorage';
import type { Business } from '../types';

const tierLabels: Record<string, string> = {
  tier1: '個人・小規模',
  tier2: '法人',
  tier3: 'スポンサー',
  tier4: '教育機関',
};

const tierColors: Record<string, 'default' | 'primary' | 'secondary' | 'warning' | 'info'> = {
  tier1: 'default',
  tier2: 'primary',
  tier3: 'warning',
  tier4: 'info',
};

export default function BusinessListPage() {
  const [businesses, setBusinesses] = useState<Business[]>([]);
  const [tierFilter, setTierFilter] = useState<string>('all');
  const [search, setSearch] = useState('');
  const [snack, setSnack] = useState<string | null>(null);

  useEffect(() => {
    setBusinesses(getBusinesses());
  }, []);

  const handleToggleStatus = (biz: Business) => {
    const newStatus = biz.status === 'active' ? 'suspended' : 'active';
    updateBusinessStatus(biz.id, newStatus);
    setBusinesses(getBusinesses());
    setSnack(`${biz.name} を${newStatus === 'active' ? '掲載再開' : '掲載停止'}しました`);
  };

  const handleExport = () => {
    const BOM = '\uFEFF';
    const headers = ['事業者名', 'ティア', 'エリア', 'ステータス', 'Instagram連携', '登録日'];
    const rows = businesses.map((b) => [
      b.name, tierLabels[b.tier], b.area,
      b.status === 'active' ? '有効' : '停止中',
      b.instagramLinked ? '連携中' : '未連携', b.registeredAt,
    ]);
    const csv = BOM + [headers.join(','), ...rows.map((r) => r.join(','))].join('\n');
    const blob = new Blob([csv], { type: 'text/csv;charset=utf-8;' });
    const url = URL.createObjectURL(blob);
    const link = document.createElement('a');
    link.href = url;
    link.download = `事業者一覧_${new Date().toISOString().slice(0, 10)}.csv`;
    document.body.appendChild(link);
    link.click();
    document.body.removeChild(link);
    URL.revokeObjectURL(url);
    setSnack('CSVをダウンロードしました');
  };

  const filtered = businesses.filter((b) => {
    if (tierFilter !== 'all' && b.tier !== tierFilter) return false;
    if (search && !b.name.includes(search) && !b.area.includes(search)) return false;
    return true;
  });

  return (
    <Box>
      <Typography variant="h5" gutterBottom>事業者管理</Typography>

      <Box sx={{ display: 'flex', gap: 2, mb: 3 }}>
        <TextField
          size="small" label="店名・エリアで検索" value={search}
          onChange={(e) => setSearch(e.target.value)} sx={{ width: 300 }}
        />
        <FormControl size="small" sx={{ minWidth: 150 }}>
          <InputLabel>ティア</InputLabel>
          <Select value={tierFilter} label="ティア" onChange={(e) => setTierFilter(e.target.value)}>
            <MenuItem value="all">全て</MenuItem>
            <MenuItem value="tier1">Tier 1（個人・小規模）</MenuItem>
            <MenuItem value="tier2">Tier 2（法人）</MenuItem>
            <MenuItem value="tier3">Tier 3（スポンサー）</MenuItem>
            <MenuItem value="tier4">Tier 4（教育機関）</MenuItem>
          </Select>
        </FormControl>
        <Button variant="outlined" onClick={handleExport}>CSVエクスポート</Button>
      </Box>

      <TableContainer component={Paper}>
        <Table size="small">
          <TableHead>
            <TableRow>
              <TableCell>事業者名</TableCell>
              <TableCell>ティア</TableCell>
              <TableCell>エリア</TableCell>
              <TableCell>ステータス</TableCell>
              <TableCell>Instagram</TableCell>
              <TableCell>登録日</TableCell>
              <TableCell>操作</TableCell>
            </TableRow>
          </TableHead>
          <TableBody>
            {filtered.map((biz) => (
              <TableRow key={biz.id}>
                <TableCell>{biz.name}</TableCell>
                <TableCell>
                  <Chip label={tierLabels[biz.tier]} color={tierColors[biz.tier]} size="small" />
                </TableCell>
                <TableCell>{biz.area}</TableCell>
                <TableCell>
                  <Chip
                    label={biz.status === 'active' ? '有効' : biz.status === 'suspended' ? '停止中' : '審査中'}
                    color={biz.status === 'active' ? 'success' : biz.status === 'suspended' ? 'error' : 'warning'}
                    size="small"
                  />
                </TableCell>
                <TableCell>{biz.instagramLinked ? '✅ 連携中' : '—'}</TableCell>
                <TableCell>{biz.registeredAt}</TableCell>
                <TableCell>
                  <IconButton size="small" title="編集"><Edit fontSize="small" /></IconButton>
                  <IconButton size="small" title={biz.status === 'active' ? '掲載停止' : '掲載再開'} onClick={() => handleToggleStatus(biz)}>
                    {biz.status === 'active' ? <Block fontSize="small" color="error" /> : <CheckCircle fontSize="small" color="success" />}
                  </IconButton>
                </TableCell>
              </TableRow>
            ))}
          </TableBody>
        </Table>
      </TableContainer>

      <Typography variant="caption" color="text.secondary" sx={{ mt: 2, display: 'block' }}>
        ※ユーザーの個人情報はこの画面からアクセスできません。事業者情報のみ表示しています。
      </Typography>

      <Snackbar open={!!snack} autoHideDuration={3000} onClose={() => setSnack(null)}>
        <Alert severity="success" onClose={() => setSnack(null)}>{snack}</Alert>
      </Snackbar>
    </Box>
  );
}
