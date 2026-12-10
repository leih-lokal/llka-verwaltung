import Route from '@ember/routing/route';
import { type Registry as Services, service } from '@ember/service';
import translationsForDeDe from 'virtual:ember-intl/translations/de-de';
import translationsForEnUs from 'virtual:ember-intl/translations/en-us';
import { connectIntl, detectLocale } from '@/lib/i18n';

export default class ApplicationRoute extends Route {
	@service declare intl: Services['intl'];

	beforeModel() {
		this.intl.addTranslations('de-de', translationsForDeDe);
		this.intl.addTranslations('en-us', translationsForEnUs);
		// Connect first, so translate()/currentLocale() never see an
		// unconnected service; setLocale also sets <html lang>
		connectIntl(this.intl);
		this.intl.setLocale([detectLocale()]);
	}
}
