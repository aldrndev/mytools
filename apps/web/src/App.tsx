import { RouterProvider } from '@tanstack/react-router';
import { MotionConfig } from 'framer-motion';
import { router } from './router';

function App() {
  return (
    <MotionConfig reducedMotion="user">
      <RouterProvider router={router} />
    </MotionConfig>
  );
}

export default App;
