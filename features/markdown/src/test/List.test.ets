import markdownParserTest from './LocalUnit.test';
import wysiwygCodecTest from './WysiwygCodec.test';
import typographyRhythmTest from './TypographyRhythm.test';

export default function testsuite() {
  markdownParserTest();
  wysiwygCodecTest();
  typographyRhythmTest();
}
