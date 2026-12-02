import { useState } from 'react';
import {
  Box, Typography, Paper, TextField, Button, Alert, Table,
  TableBody, TableCell, TableContainer, TableHead, TableRow, Chip,
} from '@mui/material';
import type { UserSupportInfo } from '../types';

/**
 * ユーザーサポートページ
 *
 * 【重要な設計原則】
 * - ユーザーの個人情報（本名・メールアドレス・住所・行動履歴）は一切表示しない
 * - 表示できるのは: ニックネーム（ユーザー自身が設定した表示名）、ポイント残高（数値のみ）、アカウント状態
 * - ポイントの利用履歴の詳細（いつどこで使ったか）は見えない
 * - チェックイン履歴は「ポイント付与の有無」を確認するための最小情報のみ
 */

const mockUserSupport: UserSupportInfo[] = [
  { userId: 'usr_anon_001', nickname: 'みかんパパ', pointBalance: 1250, accountStatus: 'active', registeredAt: '2026-04-10' },
  { userId: 'usr_anon_002', nickname: 'まつやまママ', pointBalance: 800, accountStatus: 'active', registeredAt: '2026-05-22' },
  { userId: 'usr_anon_003', nickname: '削除済みユーザー', pointBalance: 0, accountStatus: 'deleted', registeredAt: '2026-03-01' },
];

export default function UserSupportPage() {
  const [searchQuery, setSearchQuery] = useState('');
  const [results, setResults] = useState<UserSupportInfo[]>([]);
  const [searched, setSearched] = useState(false);

  const handleSearch = () => {
    setSearched(true);
    if (!searchQuery.trim()) {
      setResults([]);
      return;
    }
    const found = mockUserSupport.filter(
      (u) => u.nickname.includes(searchQuery) || u.userId.includes(searchQuery)
    );
    setResults(found);
  };

  return (
    <Box>
      <Typography variant="h5" gutterBottom>ユーザーサポート</Typography>

      <Alert severity="info" sx={{ mb: 3 }}>
        この画面ではユーザーの個人情報（本名・メールアドレス・住所・行動履歴）は一切表示されません。
        表示されるのはニックネーム・ポイント残高・アカウント状態のみです。
      </Alert>

      {/* 検索 */}
      <Paper sx={{ p: 3, mb: 3 }}>
        <Typography variant="h6" gutterBottom>ユーザー検索</Typography>
        <Box sx={{ display: 'flex', gap: 2 }}>
          <TextField
            size="small" label="ニックネームで検索" value={searchQuery}
            onChange={(e) => setSearchQuery(e.target.value)}
            onKeyDown={(e) => e.key === 'Enter' && handleSearch()}
            sx={{ width: 300 }}
            helperText="※メールアドレスでの検索はできません（個人情報保護）"
          />
          <Button variant="contained" onClick={handleSearch}>検索</Button>
        </Box>
      </Paper>

      {/* 検索結果 */}
      {searched && (
        <TableContainer component={Paper}>
          <Table size="small">
            <TableHead>
              <TableRow>
                <TableCell>ニックネーム</TableCell>
                <TableCell>ポイント残高</TableCell>
                <TableCell>アカウント状態</TableCell>
                <TableCell>登録日</TableCell>
                <TableCell>操作</TableCell>
              </TableRow>
            </TableHead>
            <TableBody>
              {results.length > 0 ? (
                results.map((user) => (
                  <TableRow key={user.userId}>
                    <TableCell>{user.nickname}</TableCell>
                    <TableCell>{user.pointBalance.toLocaleString()} pt</TableCell>
                    <TableCell>
                      <Chip
                        label={user.accountStatus === 'active' ? '有効' : user.accountStatus === 'suspended' ? '停止中' : '削除済み'}
                        color={user.accountStatus === 'active' ? 'success' : 'error'}
                        size="small"
                      />
                    </TableCell>
                    <TableCell>{user.registeredAt}</TableCell>
                    <TableCell>
                      {user.accountStatus === 'active' && (
                        <Button size="small" color="error" variant="outlined">アカウント停止</Button>
                      )}
                    </TableCell>
                  </TableRow>
                ))
              ) : (
                <TableRow>
                  <TableCell colSpan={5} align="center">該当するユーザーが見つかりません</TableCell>
                </TableRow>
              )}
            </TableBody>
          </Table>
        </TableContainer>
      )}

      <Typography variant="caption" color="text.secondary" sx={{ mt: 2, display: 'block' }}>
        ※ポイント利用履歴の詳細（いつ・どこで使用したか）はプライバシー保護のため閲覧できません。
        残高の確認のみ可能です。
      </Typography>
    </Box>
  );
}
