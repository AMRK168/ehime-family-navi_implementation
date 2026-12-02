import {
  Dialog, DialogTitle, DialogContent, DialogActions, Button, Typography, Box,
} from '@mui/material';
import type { TestScrapeResult } from '../types/eventSource';

interface TestScrapeResultDialogProps {
  open: boolean;
  result: TestScrapeResult | null;
  onClose: () => void;
}

export default function TestScrapeResultDialog({ open, result, onClose }: TestScrapeResultDialogProps) {
  return (
    <Dialog open={open} onClose={onClose} maxWidth="sm" fullWidth>
      <DialogTitle>テストスクレイプ結果</DialogTitle>
      <DialogContent>
        {result && (
          <Box sx={{ mt: 1 }}>
            <Typography variant="body1" gutterBottom>
              候補数: {result.totalCandidates}件
            </Typography>
            <Typography variant="body1" gutterBottom>
              フィルタ通過: {result.passedFilters}件
            </Typography>
            {result.passedFilters > 0 ? (
              <Box sx={{ mt: 2 }}>
                {result.sampleEvents.map((event, index) => (
                  <Typography key={index} variant="body2" sx={{ ml: 1 }}>
                    {index + 1}. {event}
                  </Typography>
                ))}
              </Box>
            ) : (
              <Typography variant="body2" sx={{ mt: 2, fontStyle: 'italic' }}>
                イベント候補が見つかりませんでした
              </Typography>
            )}
          </Box>
        )}
      </DialogContent>
      <DialogActions>
        <Button onClick={onClose}>閉じる</Button>
      </DialogActions>
    </Dialog>
  );
}
