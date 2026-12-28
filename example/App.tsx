import React, { useEffect, useState } from 'react';
import { StyleSheet, Text, View } from 'react-native';

import { report, Result, run } from './e2e';

const App = () => {
  const [result, setResult] = useState<Result>();

  useEffect(() => {
    run().then(r => {
      setResult(r);
      report(r);
    });
  }, []);

  return (
    <View style={styles.root}>
      <Text testID="result">{result ? (result.ok ? 'PASS' : 'FAIL') : 'running'}</Text>
      {result?.steps.map(step => <Text key={step}>{step}</Text>)}
      {result?.error && <Text>{result.error}</Text>}
    </View>
  );
};

const styles = StyleSheet.create({
  root: { flex: 1, justifyContent: 'center', padding: 24 },
});

export default App;
