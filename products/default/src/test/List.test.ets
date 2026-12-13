import localUnitTest from './LocalUnit.test';
import findReplaceTest from './FindReplace.test';
import syncEngineTest from './SyncEngine.test';
import webDavProtocolTest from './WebDavProtocol.test';
import codeHighlighterTest from './CodeHighlighter.test';
import externalOpenTest from './ExternalOpen.test';
import abilityHardeningTest from './AbilityHardening.test';

export default function testsuite() {
  localUnitTest();
  findReplaceTest();
  syncEngineTest();
  webDavProtocolTest();
  codeHighlighterTest();
  externalOpenTest();
  abilityHardeningTest();
}
