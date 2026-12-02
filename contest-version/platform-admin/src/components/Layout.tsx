import { useState } from 'react';
import { Outlet, useNavigate, useLocation } from 'react-router-dom';
import {
  AppBar, Toolbar, Typography, Drawer, List, ListItemButton,
  ListItemIcon, ListItemText, Box, Divider, IconButton, Chip,
} from '@mui/material';
import {
  Monitor, ToggleOn, AccountTree, Score, SmartToy,
  Public, CardGiftcard, AttachMoney, ChangeCircle, RssFeed, Menu as MenuIcon,
} from '@mui/icons-material';

const DRAWER_WIDTH = 260;

const menuItems = [
  { text: 'システム監視', icon: <Monitor />, path: '/monitor' },
  { text: 'フィーチャーフラグ', icon: <ToggleOn />, path: '/feature-flags' },
  { text: 'ティア管理', icon: <AccountTree />, path: '/tiers' },
  { text: 'スコアリング', icon: <Score />, path: '/scoring' },
  { text: 'AIモデレーション', icon: <SmartToy />, path: '/ai-moderation' },
  { text: 'テナント管理', icon: <Public />, path: '/tenants' },
  { text: '商品券マスタ', icon: <CardGiftcard />, path: '/vouchers' },
  { text: '収益ダッシュボード', icon: <AttachMoney />, path: '/revenue' },
  { text: '仕様変更承認', icon: <ChangeCircle />, path: '/change-requests' },
  { text: 'イベントソース管理', icon: <RssFeed />, path: '/event-sources' },
];

export default function Layout() {
  const [drawerOpen, setDrawerOpen] = useState(true);
  const navigate = useNavigate();
  const location = useLocation();

  return (
    <Box sx={{ display: 'flex' }}>
      <AppBar position="fixed" sx={{ zIndex: (theme) => theme.zIndex.drawer + 1 }}>
        <Toolbar>
          <IconButton color="inherit" onClick={() => setDrawerOpen(!drawerOpen)} edge="start" sx={{ mr: 2 }}>
            <MenuIcon />
          </IconButton>
          <Typography variant="h6" noWrap sx={{ flexGrow: 1 }}>
            Platform Admin — えひめファミリーナビ
          </Typography>
          <Chip label="Super Admin" color="secondary" size="small" />
        </Toolbar>
      </AppBar>

      <Drawer
        variant="persistent"
        open={drawerOpen}
        sx={{
          width: DRAWER_WIDTH,
          flexShrink: 0,
          '& .MuiDrawer-paper': { width: DRAWER_WIDTH, boxSizing: 'border-box' },
        }}
      >
        <Toolbar />
        <Divider />
        <List>
          {menuItems.map((item) => (
            <ListItemButton
              key={item.path}
              selected={location.pathname === item.path}
              onClick={() => navigate(item.path)}
            >
              <ListItemIcon>{item.icon}</ListItemIcon>
              <ListItemText primary={item.text} />
            </ListItemButton>
          ))}
        </List>
      </Drawer>

      <Box component="main" sx={{ flexGrow: 1, p: 3, ml: drawerOpen ? `${DRAWER_WIDTH}px` : 0 }}>
        <Toolbar />
        <Outlet />
      </Box>
    </Box>
  );
}
