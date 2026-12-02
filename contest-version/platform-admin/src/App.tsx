import { Routes, Route, Navigate } from 'react-router-dom';
import Layout from './components/Layout';
import SystemMonitorPage from './pages/SystemMonitorPage';
import FeatureFlagsPage from './pages/FeatureFlagsPage';
import TierManagementPage from './pages/TierManagementPage';
import ScoringPage from './pages/ScoringPage';
import AiModerationPage from './pages/AiModerationPage';
import TenantPage from './pages/TenantPage';
import VoucherMasterPage from './pages/VoucherMasterPage';
import RevenuePage from './pages/RevenuePage';
import ChangeRequestPage from './pages/ChangeRequestPage';
import PlatformEventSourcePage from './pages/PlatformEventSourcePage';

function App() {
  return (
    <Routes>
      <Route path="/" element={<Layout />}>
        <Route index element={<Navigate to="/monitor" replace />} />
        <Route path="monitor" element={<SystemMonitorPage />} />
        <Route path="feature-flags" element={<FeatureFlagsPage />} />
        <Route path="tiers" element={<TierManagementPage />} />
        <Route path="scoring" element={<ScoringPage />} />
        <Route path="ai-moderation" element={<AiModerationPage />} />
        <Route path="tenants" element={<TenantPage />} />
        <Route path="vouchers" element={<VoucherMasterPage />} />
        <Route path="revenue" element={<RevenuePage />} />
        <Route path="change-requests" element={<ChangeRequestPage />} />
        <Route path="event-sources" element={<PlatformEventSourcePage />} />
      </Route>
    </Routes>
  );
}

export default App;
