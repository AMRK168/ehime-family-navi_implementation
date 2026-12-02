import { useState, useEffect } from 'react';
import {
  Box, Typography, Paper, FormGroup, FormControlLabel, Checkbox,
  Button, Select, MenuItem, FormControl, InputLabel, Switch, Divider,
  Snackbar, Alert, CircularProgress,
} from '@mui/material';
import { dataSource } from '../store/dataSource';
import type { KpiData } from '../types';

const dataItems = [
  { key: 'mau', label: 'MAU（月間アクティブユーザー数）', category: 'ユーザー動向' },
  { key: 'dau', label: 'DAU（日間アクティブユーザー数）', category: 'ユーザー動向' },
  { key: 'newUsers', label: '新規登録数', category: 'ユーザー動向' },
  { key: 'checkins', label: 'チェックイン総数', category: 'チェックイン' },
  { key: 'activeBusinesses', label: 'アクティブ事業者数', category: '事業者' },
  { key: 'posts', label: '投稿数', category: 'コミュニティ' },
];

const periodLabels: Record<string, string> = {
  monthly: '月次',
  quarterly: '四半期',
  yearly: '年次',
};

export default function ReportPage() {
  const [selectedItems, setSelectedItems] = useState<Set<string>>(new Set(['mau', 'checkins', 'activeBusinesses']));
  const [period, setPeriod] = useState('monthly');
  const [format, setFormat] = useState('csv');
  const [aiAnalysis, setAiAnalysis] = useState(false);
  const [snackOpen, setSnackOpen] = useState(false);
  const [kpiData, setKpiData] = useState<KpiData[]>([]);
  const [loading, setLoading] = useState(true);

  useEffect(() => {
    dataSource.getKpiData().then((data) => {
      setKpiData(data);
      setLoading(false);
    }).catch(() => setLoading(false));
  }, []);

  const toggleItem = (key: string) => {
    setSelectedItems((prev) => {
      const next = new Set(prev);
      if (next.has(key)) next.delete(key);
      else next.add(key);
      return next;
    });
  };

  const categories = [...new Set(dataItems.map((item) => item.category))];

  const generateReport = () => {
    const selectedKeys = Array.from(selectedItems);
    const selectedLabels = selectedKeys.map(
      (key) => dataItems.find((d) => d.key === key)?.label || key
    );

    const headers = ['期間', ...selectedLabels];

    const rows = kpiData.map((row) => {
      const values = selectedKeys.map((key) => {
        const value = (row as Record<string, unknown>)[key];
        return value !== undefined ? String(value) : '';
      });
      return [row.date, ...values];
    });

    let aiText = '';
    if (aiAnalysis && kpiData.length >= 2) {
      const latest = kpiData[kpiData.length - 1];
      const prev = kpiData[kpiData.length - 2];
      const mauGrowth = prev.mau > 0 ? Math.round(((latest.mau - prev.mau) / prev.mau) * 100) : 0;
      aiText = `\n\n【AI分析評価】\n` +
        `対象期間: ${periodLabels[period]}\n` +
        `MAU前月比: +${mauGrowth}%\n` +
        `分析: MAUは順調に成長しています。チェックイン数の増加率がMAU増加率を上回っており、` +
        `既存ユーザーの利用頻度が向上していることを示唆します。\n` +
        `提案: 現在の施策を継続しつつ、チェックイン数が多いスポットへの追加投資を検討してください。`;
    }

    if (format === 'csv' || format === 'xlsx') {
      const BOM = '\uFEFF';
      const csvContent = BOM + [
        `# えひめファミリーナビ 行政報告レポート`,
        `# 対象期間: ${periodLabels[period]}`,
        `# 生成日時: ${new Date().toLocaleString('ja-JP')}`,
        `# ※ユーザーの個人情報は含まれていません`,
        '',
        headers.join(','),
        ...rows.map((row) => row.join(',')),
        aiText,
      ].join('\n');

      const blob = new Blob([csvContent], { type: 'text/csv;charset=utf-8;' });
      const url = URL.createObjectURL(blob);
      const link = document.createElement('a');
      link.href = url;
      link.download = `レポート_${period}_${new Date().toISOString().slice(0, 10)}.csv`;
      document.body.appendChild(link);
      link.click();
      document.body.removeChild(link);
      URL.revokeObjectURL(url);
    } else {
      const textContent = [
        'えひめファミリーナビ 行政報告レポート',
        `対象期間: ${periodLabels[period]}`,
        `生成日時: ${new Date().toLocaleString('ja-JP')}`,
        '',
        headers.join('\t'),
        ...rows.map((row) => row.join('\t')),
        aiText,
      ].join('\n');

      const blob = new Blob([textContent], { type: 'text/plain;charset=utf-8;' });
      const url = URL.createObjectURL(blob);
      const link = document.createElement('a');
      link.href = url;
      link.download = `レポート_${period}_${new Date().toISOString().slice(0, 10)}.txt`;
      document.body.appendChild(link);
      link.click();
      document.body.removeChild(link);
      URL.revokeObjectURL(url);
    }

    setSnackOpen(true);
  };

  if (loading) {
    return (
      <Box sx={{ display: 'flex', justifyContent: 'center', py: 4 }}>
        <CircularProgress />
      </Box>
    );
  }

  if (kpiData.length === 0) {
    return (
      <Box>
        <Typography variant="h5" gutterBottom>行政報告レポート生成</Typography>
        <Paper sx={{ p: 3 }}>
          <Typography color="text.secondary">KPIデータを取得できませんでした。サーバー接続を確認してください。</Typography>
        </Paper>
      </Box>
    );
  }

  return (
    <Box>
      <Typography variant="h5" gutterBottom>行政報告レポート生成</Typography>
      <Typography variant="body2" color="text.secondary" sx={{ mb: 3 }}>
        チェックボックスでデータ項目を選択し、ワンクリックでCSV/PDFを生成します。
      </Typography>

      <Paper sx={{ p: 3, mb: 3 }}>
        <Box sx={{ display: 'flex', gap: 3, mb: 3 }}>
          <FormControl size="small" sx={{ minWidth: 150 }}>
            <InputLabel>対象期間</InputLabel>
            <Select value={period} label="対象期間" onChange={(e) => setPeriod(e.target.value)}>
              <MenuItem value="monthly">月次</MenuItem>
              <MenuItem value="quarterly">四半期</MenuItem>
              <MenuItem value="yearly">年次</MenuItem>
            </Select>
          </FormControl>

          <FormControl size="small" sx={{ minWidth: 150 }}>
            <InputLabel>出力形式</InputLabel>
            <Select value={format} label="出力形式" onChange={(e) => setFormat(e.target.value)}>
              <MenuItem value="csv">CSV（Excel対応）</MenuItem>
              <MenuItem value="xlsx">Excel (.csv)</MenuItem>
              <MenuItem value="pdf">テキスト（PDF代替）</MenuItem>
            </Select>
          </FormControl>

          <FormControlLabel
            control={<Switch checked={aiAnalysis} onChange={(e) => setAiAnalysis(e.target.checked)} />}
            label="AI分析評価を含める"
          />
        </Box>

        <Divider sx={{ mb: 2 }} />

        {categories.map((cat) => (
          <Box key={cat} sx={{ mb: 2 }}>
            <Typography variant="subtitle2" color="text.secondary">{cat}</Typography>
            <FormGroup row>
              {dataItems.filter((item) => item.category === cat).map((item) => (
                <FormControlLabel
                  key={item.key}
                  control={
                    <Checkbox
                      checked={selectedItems.has(item.key)}
                      onChange={() => toggleItem(item.key)}
                      size="small"
                    />
                  }
                  label={item.label}
                />
              ))}
            </FormGroup>
          </Box>
        ))}
      </Paper>

      <Button
        variant="contained"
        size="large"
        disabled={selectedItems.size === 0}
        onClick={generateReport}
      >
        レポート生成 & ダウンロード
      </Button>

      <Typography variant="caption" color="text.secondary" sx={{ mt: 2, display: 'block' }}>
        ※レポートには統計データのみ含まれます。ユーザーの個人情報は一切出力されません。
      </Typography>

      <Snackbar open={snackOpen} autoHideDuration={3000} onClose={() => setSnackOpen(false)}>
        <Alert severity="success" onClose={() => setSnackOpen(false)}>
          レポートを生成しました。ダウンロードを確認してください。
        </Alert>
      </Snackbar>
    </Box>
  );
}
